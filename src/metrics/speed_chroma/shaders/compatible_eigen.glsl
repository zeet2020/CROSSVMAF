/**
 *
 *  Copyright 2016-2025 Netflix, Inc.
 *
 *     Licensed under the BSD+Patent License (the "License");
 *     you may not use this file except in compliance with the License.
 *     You may obtain a copy of the License at
 *
 *         https://opensource.org/licenses/BSDplusPatent
 *
 *     Unless required by applicable law or agreed to in writing, software
 *     distributed under the License is distributed on an "AS IS" BASIS,
 *     WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 *     See the License for the specific language governing permissions and
 *     limitations under the License.
 *
 */

// Integer transcription of Netflix/vmaf speed.c, pinned at
// f85a853692a8c730d0270cd733c8bb30b5b93b7c (BSD-2-Clause-Patent).
// Operation order, binary32/binary64 promotions, thresholds and iteration
// limits are intentional compatibility requirements.
// Only lane zero advances the serial eigen iteration. Keeping its state in
// invocation-private storage avoids a shared-memory load/store dependency
// for every scalar update; the result is published once after convergence.
uint eigen_d[25];
uint eigen_sd[25];
const uvec2 compatible_epsilon = uvec2(0xa0b5ed8du, 0x3eb0c6f7u);

uint eigen_pythagoras(uint a, uint b) {
    return b32_sqrt(b32_add(b32_mul(a, a), b32_mul(b, b)));
}
void eigen_chop(uint base, uint count) {
    for (uint i = 0u; i + 1u < count; ++i) {
        const uint scale = b32_add(b32_abs(eigen_d[base + i]), b32_abs(eigen_d[base + i + 1u]));
        if (b32_lt_scaled_epsilon(b32_abs(eigen_sd[base + i]), scale)) eigen_sd[base + i] = 0u;
    }
}
uint eigen_trailing(uint base, uint count) {
    const uint a = eigen_d[base + count - 2u], b = eigen_d[base + count - 1u];
    const uint ab = eigen_sd[base + count - 2u];
    // Halving a binary32 input is exact in binary64 before narrowing, so
    // the direct integer binary32 division has identical final rounding.
    const uint dt = b32_div(b32_sub(a, b), 0x40000000u);
    if (b32_lt(0u, dt)) return b32_sub(b, b32_mul(ab, b32_div(ab, b32_add(dt, eigen_pythagoras(dt, ab)))));
    if (b32_eq(dt, 0u)) return b32_sub(b, b32_abs(ab));
    return b32_add(b, b32_mul(ab, b32_div(ab, b32_add(b32_neg(dt), eigen_pythagoras(dt, ab)))));
}
void eigen_givens(uint a, uint b, out uint c, out uint s) {
    if (b32_eq(b, 0u)) { c = 0x3f800000u; s = 0u; }
    else if (b32_lt(b32_abs(a), b32_abs(b))) {
        const uint t = b32_div(b32_neg(a), b);
        const uint s1 = b32_rsqrt_unit(b32_add(0x3f800000u, b32_mul(t, t)));
        s = s1; c = b32_mul(s1, t);
    } else {
        const uint t = b32_div(b32_neg(b), a);
        const uint c1 = b32_rsqrt_unit(b32_add(0x3f800000u, b32_mul(t, t)));
        c = c1; s = b32_mul(c1, t);
    }
}
void eigen_rotate(uint c, uint s, uint ap, uint bp, uint aq,
                  out uint ap1, out uint bp1, out uint aq1) {
    ap1 = b32_add(b32_mul(c, b32_sub(b32_mul(c, ap), b32_mul(s, bp))),
                   b32_mul(s, b32_sub(b32_mul(s, aq), b32_mul(c, bp))));
    bp1 = b32_sub(b32_mul(c, b32_add(b32_mul(s, ap), b32_mul(c, bp))),
                   b32_mul(s, b32_add(b32_mul(s, bp), b32_mul(c, aq))));
    aq1 = b32_add(b32_mul(s, b32_add(b32_mul(s, ap), b32_mul(c, bp))),
                   b32_mul(c, b32_add(b32_mul(s, bp), b32_mul(c, aq))));
}
void eigen_qr_step(uint base, uint count) {
    uint mu = eigen_trailing(base, count);
    if (b32_lt_scaled_epsilon(b32_add(b32_abs(eigen_d[base]), b32_abs(eigen_sd[base])), b32_abs(mu))) mu = 0u;
    uint x = b32_sub(eigen_d[base], mu), z = eigen_sd[base];
    uint ak = 0u, bk = 0u, zk = 0u;
    uint ap = eigen_d[base], bp = eigen_sd[base], aq = eigen_d[base + 1u];
    if (count == 2u) {
        uint c, s, ap1, bp1, aq1;
        eigen_givens(x, z, c, s); eigen_rotate(c, s, ap, bp, aq, ap1, bp1, aq1);
        eigen_d[base] = ap1; eigen_sd[base] = bp1; eigen_d[base + 1u] = aq1;
        return;
    }
    uint bq = eigen_sd[base + 1u];
    for (uint k = 0u; k + 1u < count; ++k) {
        uint c, s, ap1, bp1, aq1;
        eigen_givens(x, z, c, s);
        const uint bk1 = b32_sub(b32_mul(c, bk), b32_mul(s, zk));
        eigen_rotate(c, s, ap, bp, aq, ap1, bp1, aq1);
        const uint zp1 = b32_mul(b32_neg(s), bq), bq1 = b32_mul(c, bq);
        ak = ap1; bk = bp1; zk = zp1; ap = aq1; bp = bq1;
        if (k + 2u < count) aq = eigen_d[base + k + 2u];
        if (k + 3u < count) bq = eigen_sd[base + k + 2u];
        eigen_d[base + k] = ak;
        if (k > 0u) eigen_sd[base + k - 1u] = bk1;
        if (k + 2u < count) eigen_sd[base + k + 1u] = bp;
        x = bk; z = zk;
    }
    eigen_d[base + count - 1u] = ap;
    eigen_sd[base + count - 2u] = bk;
}
void eigen_solve() {
    eigen_chop(0u, 25u);
    int end = 24;
    uint iteration = 0u;
    while (end > 0 && iteration < 500u) {
        if (b32_eq(eigen_sd[end - 1], 0u)) { --end; continue; }
        int start = end - 1;
        while (start > 0 && !b32_eq(eigen_sd[start - 1], 0u)) --start;
        const uint count = uint(end - start + 1);
        eigen_qr_step(uint(start), count);
        eigen_chop(uint(start), count);
        ++iteration;
    }
}
