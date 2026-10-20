// Cooperative fallback: each centered sample is rounded exactly once, then
// reused without changing any covariance entry's row-major multiply/add chain.
shared uint covariance_pending[325];
shared uint covariance_pending_count;
shared uint covariance_component_mask;
shared uvec2 covariance_centered[25 * 16];

void complete_covariance() {
    const uint lane = gl_LocalInvocationID.x;
    const uint group = gl_WorkGroupID.x;
    if (scratch.values[current_index(670u)].x != 0u) return;
    const uint groups = scratch.values[current_index(652u)].y;
    // Uniform per workgroup; inactive groups never reach a barrier or modulo.
    if (group >= groups) return;
    if (lane == 0u) {
        covariance_pending_count = 0u;
        covariance_component_mask = 0u;
    }
    barrier();
    for (uint entry = lane; entry < 625u; entry += 64u) {
        const uint x = entry / 25u, y = entry % 25u;
        // Filter ownership before reading flags: other groups may already be
        // publishing their results. Each independent entry has one writer.
        if (y <= x && entry % groups == group && scratch.values[current_index(entry)].y == 0u) {
            const uint slot = atomicAdd(covariance_pending_count, 1u);
            covariance_pending[slot] = entry;
            atomicOr(covariance_component_mask, (1u << x) | (1u << y));
        }
    }
    barrier();
    const uint count = covariance_pending_count;
    const uint components = uint(bitCount(covariance_component_mask));
    const bool tiled = components < 2u * count;
    if (lane == 0u) {
        // Diagnostic operation counts per sample, not timing measurements.
        const uint diagnostic = 654u + 2u * group;
        scratch.values[current_index(diagnostic)] = uvec2(count, components);
        scratch.values[current_index(diagnostic + 1u)] = uvec2(tiled ? components : 2u * count, tiled ? 1u : 0u);
    }
    if (count == 0u) return;
    if (!tiled) {
        for (uint slot = lane; slot < count; slot += 64u) {
            const uint entry = covariance_pending[slot], x = entry / 25u, y = entry % 25u;
            const uint value = sequential_covariance(x, y);
            put_value(entry, value); put_value(y * 25u + x, value);
        }
        return;
    }
    // The planner guarantees count <= 64. Keep one accumulator per lane,
    // rather than serializing several complete dot products in private arrays.
    const bool owns_entry = lane < count;
    const uint entry = owns_entry ? covariance_pending[lane] : 0u;
    const uint x = entry / 25u, y = entry % 25u;
    uvec2 sum = uvec2(0u);
    for (uint begin = 0u; begin < parameters.covariance_sample_count; begin += 16u) {
        const uint length = min(16u, parameters.covariance_sample_count - begin);
        for (uint cell = lane; cell < 25u * 16u; cell += 64u) {
            const uint component = cell / 16u, offset = cell % 16u;
            if (offset < length && (covariance_component_mask & (1u << component)) != 0u) {
                const uint sample_index = begin + offset;
                const uint row = sample_index / parameters.submatrix_width;
                const uint column = sample_index % parameters.submatrix_width;
                const uint source = (component / 5u + row) * parameters.operating_width + component % 5u + column;
                covariance_centered[cell] = b64_sub(b64_from_b32(load_sample(source)), b64_from_b32(get_value(625u + component)));
            }
        }
        barrier();
        if (owns_entry)
            for (uint offset = 0u; offset < length; ++offset)
                sum = b64_add(sum, b64_mul(covariance_centered[x * 16u + offset], covariance_centered[y * 16u + offset]));
        barrier();
    }
    if (owns_entry) {
        const uint value = b32_from_b64(b64_div(sum, b64_from_uint(parameters.covariance_sample_count)));
        put_value(entry, value); put_value(y * 25u + x, value);
    }
}
