// Compatible-only workspace, below the tridiagonal region at slot 949.
const uint covariance_variance_bound_base = 700u;
const uint covariance_diagonal_center_base = 725u;

// For a positive finite binary64 value, the next bit pattern is its successor.
// Zero is exact here; preserving it avoids introducing a subnormal bound.
uvec2 covariance_positive_successor(uvec2 value) {
    return cv_u64_is_zero(value) ? value : cv_u64_add(value, uvec2(1u, 0u));
}

uvec2 covariance_variance_upper(uvec4 exact_sum, int grid) {
    const uvec2 rounded = ib_pack(exact_sum, 2 * grid, false, 53u, 11u);
    const uvec2 numerator_upper = covariance_positive_successor(rounded);
    return covariance_positive_successor(b64_div(numerator_upper,
        b64_from_uint(parameters.covariance_sample_count)));
}

bool refine_covariance(uint x, uint y, out uint value) {
    const uvec2 vx = scratch.values[current_index(covariance_variance_bound_base + x)];
    const uvec2 vy = scratch.values[current_index(covariance_variance_bound_base + y)];
    const uvec2 total = b64_add(vx, vy);
    if (cv_u64_is_zero(total) || ib_negative(total, 53u, 11u) ||
        ib_is_nan(total, 53u, 11u) || ib_is_inf(total, 53u, 11u)) return false;
    // A >= (sum a^2 + sum b^2)/(2*N) >= sum |a*b|/N.
    const uvec2 magnitude_upper = b64_mul(covariance_positive_successor(total),
        uvec2(0u, 0x3fe00000u));
    const int count_bits = int(scratch.values[current_index(651u)].y);
    // E = 4*max(2^ceil(log2 N),4)*u64*A. Multiplication by this
    // power of two is exact throughout the guarded integer-grid domain.
    const uvec2 radius = b64_mul(magnitude_upper,
        ib_pack(uvec4(1u, 0u, 0u, 0u), max(count_bits, 2) - 51, false, 53u, 11u));
    const uvec2 center = scratch.values[current_index(x == y
        ? covariance_diagonal_center_base + x : y * 25u + x)];
    const uint low = b32_from_b64(b64_sub(center, radius));
    const uint high = b32_from_b64(b64_add(center, radius));
    value = low;
    return low == high && b32_abs(low) != 0u && b32_abs(low) < 0x7f800000u;
}
