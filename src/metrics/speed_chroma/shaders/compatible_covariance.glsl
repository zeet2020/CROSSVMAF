// Exact displacement moments, followed by a certificate for the upstream
// sequential binary64 graph's final binary32 rounding. See the proof in
// docs/SPEED_CHROMA_MATH.md. Slots 650/651 are produced by compute_mean.
shared uvec4 covariance_products[320];
shared uvec4 covariance_sums[320];

uvec2 covariance_integer(uint value, int grid) {
    uvec2 mantissa; int power;
    ib_decode(uvec2(value, 0u), 24u, 8u, mantissa, power);
    const int shift = power - grid;
    const uvec2 magnitude = shift >= 0 ? cv_u64_shift_left(mantissa, uint(shift))
                                     : cv_u64_shift_right(mantissa, uint(-shift));
    return (value & 0x80000000u) != 0u ? cv_u64_negate(magnitude) : magnitude;
}

bool certify_covariance(uvec4 exact_sum, int grid, out uint value, out uvec2 center) {
    const uvec2 bound_parameters = scratch.values[current_index(651u)];
    const int upper = int(bound_parameters.x), count_bits = int(bound_parameters.y);
    center = b64_div(
        ib_pack(cv_i128_magnitude(exact_sum), 2 * grid, cv_i128_negative(exact_sum), 53u, 11u),
        b64_from_uint(parameters.covariance_sample_count));
    // E = 8 * max(2^ceil(log2 N), 8) * u64 * M^2, M = 2^upper.
    // It covers the upstream graph, conversion/division of the exact sum,
    // and rounding of these two endpoints; no directed float instructions.
    const uvec2 error = ib_pack(uvec4(1u, 0u, 0u, 0u),
        2 * upper + max(count_bits, 3) - 50, false, 53u, 11u);
    const uint low = b32_from_b64(b64_sub(center, error));
    const uint high = b32_from_b64(b64_add(center, error));
    value = low;
    // Preserve signed-zero and exceptional behavior using the original graph.
    return low == high && b32_abs(low) != 0u && b32_abs(low) < 0x7f800000u;
}

void compute_covariance() {
    const uint displacement = gl_WorkGroupID.x;
    if (displacement >= 41u) return;
    const uint lane = gl_LocalInvocationID.x;
    const uint dy = displacement < 5u ? 0u : 1u + (displacement - 5u) / 9u;
    const int dx = displacement < 5u ? int(displacement) : int((displacement - 5u) % 9u) - 4;
    const uint first_column = uint(max(-dx, 0));
    const uint columns = 5u - uint(abs(dx)), rows = 5u - dy;
    const uint first_row = lane / columns, position = lane % columns;
    const bool owner = first_row < rows;
    const uint x = first_row * 5u + first_column + position;
    const uint y = uint(int(x + dy * 5u) + dx);
    const uvec2 metadata = scratch.values[current_index(650u)];
    uint value = 0u;
    uvec2 center = uvec2(0u);
    bool certified = false;
    if (metadata.y != 0u) {
        const int grid = int(metadata.x);
        const uint source_rows = parameters.submatrix_height + rows - 1u;
        uvec4 product = uvec4(0u);
        uvec2 sum_x = uvec2(0u), sum_y = uvec2(0u);
        for (uint batch = 0u; batch < source_rows; batch += 64u) {
            const uint row = batch + lane;
            if (row < source_rows) {
                const uint a = row * parameters.operating_width + first_column;
                const uint b = uint(int(a + dy * parameters.operating_width) + dx);
                uvec4 row_product = uvec4(0u);
                uvec2 row_x = uvec2(0u), row_y = uvec2(0u);
                for (uint column = 0u; column < parameters.submatrix_width; ++column) {
                    const uvec2 vx = covariance_integer(load_sample(a + column), grid);
                    const uvec2 vy = covariance_integer(load_sample(b + column), grid);
                    row_product = cv_u128_add(row_product, cv_i64_multiply_wide(vx, vy));
                    row_x = cv_u64_add(row_x, vx); row_y = cv_u64_add(row_y, vy);
                }
                for (uint p = 0u; p < columns; ++p) {
                    covariance_products[p * 64u + lane] = row_product;
                    covariance_sums[p * 64u + lane] = uvec4(row_x, row_y);
                    if (p + 1u < columns) {
                        const uvec2 ax = covariance_integer(load_sample(a + p), grid);
                        const uvec2 ay = covariance_integer(load_sample(b + p), grid);
                        const uvec2 bx = covariance_integer(load_sample(a + p + parameters.submatrix_width), grid);
                        const uvec2 by = covariance_integer(load_sample(b + p + parameters.submatrix_width), grid);
                        row_product = cv_u128_add(cv_u128_subtract(row_product,
                            cv_i64_multiply_wide(ax, ay)), cv_i64_multiply_wide(bx, by));
                        row_x = cv_u64_add(cv_u64_subtract(row_x, ax), bx);
                        row_y = cv_u64_add(cv_u64_subtract(row_y, ay), by);
                    }
                }
            }
            barrier();
            if (owner) {
                const uint end = min(batch + 64u, first_row + parameters.submatrix_height);
                for (uint r = max(batch, first_row); r < end; ++r) {
                    const uint index = position * 64u + r - batch;
                    product = cv_u128_add(product, covariance_products[index]);
                    sum_x = cv_u64_add(sum_x, covariance_sums[index].xy);
                    sum_y = cv_u64_add(sum_y, covariance_sums[index].zw);
                }
            }
            barrier();
        }
        if (owner) {
            const uvec2 mx = covariance_integer(get_value(625u + x), grid);
            const uvec2 my = covariance_integer(get_value(625u + y), grid);
            product = cv_u128_subtract(product, cv_i64_multiply_wide(my, sum_x));
            product = cv_u128_subtract(product, cv_i64_multiply_wide(mx, sum_y));
            const uvec2 scaled_mean = cv_i64_multiply_wide(mx, uvec2(parameters.covariance_sample_count, 0u)).xy;
            product = cv_u128_add(product, cv_i64_multiply_wide(scaled_mean, my));
            certified = certify_covariance(product, grid, value, center);
            if (x == y) {
                scratch.values[current_index(covariance_variance_bound_base + x)] = covariance_variance_upper(product, grid);
                scratch.values[current_index(covariance_diagonal_center_base + x)] = center;
            }
        }
    }
    if (!owner) return;
    if (certified) {
        scratch.values[current_index(x * 25u + y)] = uvec2(value, 1u);
        scratch.values[current_index(y * 25u + x)] = uvec2(value, 1u);
    } else {
        // Lower-triangle flags remain authoritative. Until planning/completion
        // restores symmetry, an uncertain off-diagonal's mirror stores its
        // binary64 candidate; diagonal candidates have separate slots.
        if (x != y) scratch.values[current_index(x * 25u + y)] = center;
        scratch.values[current_index(y * 25u + x)] = uvec2(0u);
    }
}
