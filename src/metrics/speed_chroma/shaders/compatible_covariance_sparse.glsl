// A small pending set still contains full-length sequential accumulations.
// Parallelize each sample's independent subtractions/product, then fold the
// exact product bits in their original order. No tree reduction or FMA.
shared uvec2 covariance_sparse_products[64];
void sparse_covariance() {
    const uint task = gl_WorkGroupID.x, lane = gl_LocalInvocationID.x;
    if (scratch.values[current_index(670u)].x == 0u || task >= get_value(652u)) return;
    const uint entry = scratch.values[current_index(750u + task / 2u)][task % 2u];
    const uint x = entry / 25u, y = entry % 25u;
    const uvec2 mx = b64_from_b32(get_value(625u + x)), my = b64_from_b32(get_value(625u + y));
    uvec2 sum = uvec2(0u);
    for (uint begin = 0u; begin < parameters.covariance_sample_count; begin += 64u) {
        const uint sample_index = begin + lane;
        if (sample_index < parameters.covariance_sample_count) {
            const uint row = sample_index / parameters.submatrix_width;
            const uint column = sample_index % parameters.submatrix_width;
            const uint ix = (x / 5u + row) * parameters.operating_width + x % 5u + column;
            const uint iy = (y / 5u + row) * parameters.operating_width + y % 5u + column;
            const uvec2 a = b64_sub(b64_from_b32(load_sample(ix)), mx);
            const uvec2 b = x == y ? a : b64_sub(b64_from_b32(load_sample(iy)), my);
            covariance_sparse_products[lane] = b64_mul(a, b);
        }
        barrier();
        if (lane == 0u)
            for (uint i = 0u; i < min(64u, parameters.covariance_sample_count - begin); ++i)
                sum = b64_add(sum, covariance_sparse_products[i]);
        barrier();
    }
    if (lane == 0u) {
        const uint value = b32_from_b64(b64_div(sum, b64_from_uint(parameters.covariance_sample_count)));
        put_value(entry, value); put_value(y * 25u + x, value);
        scratch.values[current_index(780u + task)] = uvec2(1u, x == y ? 1u : 2u);
    }
}
