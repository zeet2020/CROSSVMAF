// This separate dispatch snapshots the global fallback workload before any
// completion group starts publishing results. No CPU readback is involved.
shared uvec4 covariance_plan_counts[64];
shared uint covariance_plan_masks[64];
shared uint covariance_refined_counts[64];
shared uint covariance_sparse_entries[32];
shared uint covariance_sparse_count;
shared uint covariance_sparse_mode;
void plan_covariance() {
    const uint lane = gl_LocalInvocationID.x;
    if (lane == 0u) covariance_sparse_count = 0u;
    barrier();
    uvec4 counts = uvec4(0u);
    uint mask = 0u;
    uint refined = 0u;
    const bool safe_grid = scratch.values[current_index(650u)].y != 0u;
    for (uint entry = lane; entry < 625u; entry += 64u) {
        const uint x = entry / 25u, y = entry % 25u;
        // Mirrors are temporary candidate storage and may be rewritten by
        // their owning lane. Never inspect their flags from another lane.
        if (y > x) continue;
        if (scratch.values[current_index(entry)].y == 0u) {
            uint value = 0u;
            if (safe_grid && refine_covariance(x, y, value)) {
                scratch.values[current_index(entry)] = uvec2(value, 1u);
                scratch.values[current_index(y * 25u + x)] = uvec2(value, 1u);
                ++refined;
            } else {
                ++counts[entry % 4u]; mask |= (1u << x) | (1u << y);
                const uint slot = atomicAdd(covariance_sparse_count, 1u);
                if (slot < 32u) covariance_sparse_entries[slot] = entry;
            }
        }
    }
    covariance_plan_counts[lane] = counts;
    covariance_plan_masks[lane] = mask;
    covariance_refined_counts[lane] = refined;
    if (lane < 16u) scratch.values[current_index(654u + lane)] = uvec2(0u);
    if (lane < 32u) scratch.values[current_index(780u + lane)] = uvec2(0u);
    barrier();
    if (lane == 0u) {
        for (uint i = 1u; i < 64u; ++i) {
            counts += covariance_plan_counts[i]; mask |= covariance_plan_masks[i];
            refined += covariance_refined_counts[i];
        }
        const uint count = counts.x + counts.y + counts.z + counts.w;
        // Each completion lane owns at most one dot product. Eight residues
        // partition the entire 325-entry lower triangle into <= 64 entries.
        const uint maximum = max(max(counts.x, counts.y), max(counts.z, counts.w));
        covariance_sparse_mode = count != 0u && count <= min(speed_covariance_sparse_limit, 32u) ? 1u : 0u;
        const uint groups = count == 0u ? 0u : covariance_sparse_mode != 0u ? count : maximum > 64u ? 8u : 4u;
        scratch.values[current_index(652u)] = uvec2(count, groups);
        scratch.values[current_index(653u)] = uvec2(uint(bitCount(mask)), refined);
        scratch.values[current_index(670u)] = uvec2(covariance_sparse_mode, 0u);
    }
    barrier();
    if (covariance_sparse_mode != 0u && lane * 2u < covariance_sparse_count)
        scratch.values[current_index(750u + lane)] = uvec2(covariance_sparse_entries[lane * 2u],
            lane * 2u + 1u < covariance_sparse_count ? covariance_sparse_entries[lane * 2u + 1u] : 0u);
}
