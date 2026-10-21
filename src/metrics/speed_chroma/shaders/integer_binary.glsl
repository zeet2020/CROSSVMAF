#ifndef CROSSVMAF_SPEED_INTEGER_BINARY_GLSL
#define CROSSVMAF_SPEED_INTEGER_BINARY_GLSL
#include "glsl/binary32_quantize.glsl"

uvec2 ib_one() { return uvec2(1u, 0u); }
uvec2 ib_sign_mask(uint p, uint e) { return cv_u64_shift_left(ib_one(), p + e - 1u); }
uvec2 ib_hidden(uint p) { return cv_u64_shift_left(ib_one(), p - 1u); }
uvec2 ib_fraction_mask(uint p) { return cv_u64_subtract(ib_hidden(p), ib_one()); }
bool ib_negative(uvec2 a, uint p, uint e) { return !cv_u64_is_zero(a & ib_sign_mask(p, e)); }
uvec2 ib_abs(uvec2 a, uint p, uint e) { return a & ~ib_sign_mask(p, e); }
uvec2 ib_negate(uvec2 a, uint p, uint e) { return a ^ ib_sign_mask(p, e); }
uvec2 ib_infinity(bool negative, uint p, uint e) {
    return cv_u64_shift_left(uvec2((1u << e) - 1u, 0u), p - 1u) |
        (negative ? ib_sign_mask(p, e) : uvec2(0u));
}
uvec2 ib_nan(uint p, uint e) { return ib_infinity(false, p, e) | cv_u64_shift_left(ib_one(), p - 2u); }
bool ib_is_nan(uvec2 a, uint p, uint e) { return cv_u64_less(ib_infinity(false, p, e), ib_abs(a, p, e)); }
bool ib_is_inf(uvec2 a, uint p, uint e) { return cv_u64_equal(ib_abs(a, p, e), ib_infinity(false, p, e)); }
bool ib_is_zero(uvec2 a, uint p, uint e) { return cv_u64_is_zero(ib_abs(a, p, e)); }

uvec4 ib_shift_left(uvec2 value, uint shift) {
    if (shift == 0u) return uvec4(value, 0u, 0u);
    if (shift < 64u) return uvec4(cv_u64_shift_left(value, shift), cv_u64_shift_right(value, 64u - shift));
    return uvec4(0u, 0u, cv_u64_shift_left(value, shift - 64u));
}
uvec2 ib_shift_jam(uvec2 value, uint shift) {
    if (shift == 0u) return value;
    if (shift >= 64u) return uvec2(cv_u64_is_zero(value) ? 0u : 1u, 0u);
    return cv_u64_shift_right(value, shift) |
        uvec2(cv_u64_is_zero(cv_u64_shift_left(value, 64u - shift)) ? 0u : 1u, 0u);
}
int ib_highest(uvec4 value) {
    if (!cv_u64_is_zero(value.zw)) return 64 + cv_u64_msb(value.zw);
    return cv_u64_msb(value.xy);
}
uvec2 ib_round_shift(uvec4 value, uint shift) {
    if (shift == 0u) return value.xy;
    if (shift > 128u) return uvec2(0u);
    if (shift == 128u) {
        const bool greater = value.w > 0x80000000u ||
            (value.w == 0x80000000u && any(notEqual(value.xyz, uvec3(0u))));
        return uvec2(greater ? 1u : 0u, 0u);
    }
    uvec2 retained = uvec2(0u);
    const uint word = shift >> 5u;
    const uint offset = shift & 31u;
    for (uint i = 0u; i < 2u; ++i) {
        const uint source = word + i;
        if (source < 4u) retained[i] = value[source] >> offset;
        if (offset != 0u && source + 1u < 4u) retained[i] |= value[source + 1u] << (32u - offset);
    }
    const uint guard_index = shift - 1u;
    const uint guard_word = guard_index >> 5u;
    const uint guard_offset = guard_index & 31u;
    const bool guard = ((value[guard_word] >> guard_offset) & 1u) != 0u;
    bool sticky = false;
    for (uint i = 0u; i < 4u; ++i) if (i < guard_word) sticky = sticky || value[i] != 0u;
    if (guard_offset != 0u) sticky = sticky || (value[guard_word] & ((1u << guard_offset) - 1u)) != 0u;
    if (guard && (sticky || (retained.x & 1u) != 0u)) retained = cv_u64_add(retained, ib_one());
    return retained;
}

uvec2 ib_pack(uvec4 magnitude, int power, bool negative, uint p, uint e) {
    const uvec2 sign = negative ? ib_sign_mask(p, e) : uvec2(0u);
    if (all(equal(magnitude, uvec4(0u)))) return sign;
    const int bias = (1 << (e - 1u)) - 1;
    const int top = ib_highest(magnitude);
    int exponent = top + power + bias;
    const bool subnormal = exponent <= 0;
    const int shift = subnormal ? 1 - bias - int(p - 1u) - power : top - int(p - 1u);
    uvec2 significand = shift >= 0 ? ib_round_shift(magnitude, uint(shift))
        : cv_u64_shift_left(magnitude.xy, uint(-shift));
    const uvec2 hidden = ib_hidden(p);
    if (subnormal) exponent = cv_u64_less(significand, hidden) ? 0 : 1;
    else if (!cv_u64_less(significand, cv_u64_shift_left(hidden, 1u))) {
        significand = cv_u64_shift_right(significand, 1u); ++exponent;
    }
    if (exponent >= int((1u << e) - 1u)) return ib_infinity(negative, p, e);
    return sign | cv_u64_shift_left(uvec2(uint(exponent), 0u), p - 1u) | (significand & ib_fraction_mask(p));
}
void ib_decode(uvec2 bits, uint p, uint e, out uvec2 mantissa, out int power) {
    const uint exponent = cv_u64_shift_right(bits, p - 1u).x & ((1u << e) - 1u);
    mantissa = (bits & ib_fraction_mask(p)) | (exponent != 0u ? ib_hidden(p) : uvec2(0u));
    power = int(exponent == 0u ? 1u : exponent) - ((1 << (e - 1u)) - 1) - int(p - 1u);
}
void ib_normalized(uvec2 bits, uint p, uint e, out uvec2 mantissa, out int power) {
    ib_decode(bits, p, e, mantissa, power);
    if (!cv_u64_is_zero(mantissa)) {
        const int shift = int(p - 1u) - cv_u64_msb(mantissa);
        mantissa = cv_u64_shift_left(mantissa, uint(shift)); power -= shift;
    }
}
uvec2 ib_convert(uvec2 value, uint p0, uint e0, uint p1, uint e1) {
    if (ib_is_nan(value, p0, e0)) return ib_nan(p1, e1);
    const bool sign = ib_negative(value, p0, e0);
    if (ib_is_inf(value, p0, e0)) return ib_infinity(sign, p1, e1);
    uvec2 mantissa; int power; ib_decode(value, p0, e0, mantissa, power);
    return ib_pack(uvec4(mantissa, 0u, 0u), power, sign, p1, e1);
}
uvec2 ib_from_q32(uvec2 value, uint p, uint e) {
    return ib_pack(uvec4(cv_i64_magnitude(value), 0u, 0u), -32, cv_i64_negative(value), p, e);
}
uvec2 ib_to_q32(uvec2 value, uint p, uint e) {
    if (ib_is_nan(value, p, e)) return uvec2(0u);
    const bool sign = ib_negative(value, p, e);
    if (ib_is_inf(value, p, e)) return cv_i64_apply_magnitude_saturating(uvec2(0u), sign, true);
    uvec2 mantissa; int power; ib_decode(value, p, e, mantissa, power);
    const int shift = power + 32;
    if (shift >= 0) {
        if (shift >= 64 || cv_u64_msb(mantissa) + shift >= 64)
            return cv_i64_apply_magnitude_saturating(uvec2(0u), sign, true);
        return cv_i64_apply_magnitude_saturating(cv_u64_shift_left(mantissa, uint(shift)), sign, false);
    }
    return cv_i64_apply_magnitude_saturating(cv_u64_shift_right_rne(mantissa, uint(-shift)), sign, false);
}
bool ib_equal(uvec2 a, uvec2 b, uint p, uint e) {
    return !ib_is_nan(a, p, e) && !ib_is_nan(b, p, e) &&
        (cv_u64_equal(a, b) || (ib_is_zero(a, p, e) && ib_is_zero(b, p, e)));
}
bool ib_less(uvec2 a, uvec2 b, uint p, uint e) {
    if (ib_is_nan(a, p, e) || ib_is_nan(b, p, e) || (ib_is_zero(a, p, e) && ib_is_zero(b, p, e))) return false;
    if (ib_negative(a, p, e) != ib_negative(b, p, e)) return ib_negative(a, p, e);
    return ib_negative(a, p, e) ? cv_u64_less(b, a) : cv_u64_less(a, b);
}
uvec2 ib_add(uvec2 a, uvec2 b, uint p, uint e) {
    if (ib_is_nan(a, p, e) || ib_is_nan(b, p, e)) return ib_nan(p, e);
    if (ib_is_inf(a, p, e)) return ib_is_inf(b, p, e) && ib_negative(a, p, e) != ib_negative(b, p, e) ? ib_nan(p, e) : a;
    if (ib_is_inf(b, p, e)) return b;
    if (ib_is_zero(a, p, e) && ib_is_zero(b, p, e))
        return ib_negative(a, p, e) && ib_negative(b, p, e) ? ib_sign_mask(p, e) : uvec2(0u);
    if (ib_is_zero(a, p, e)) return b;
    if (ib_is_zero(b, p, e)) return a;
    uvec2 x, y; int xp, yp; ib_normalized(a, p, e, x, xp); ib_normalized(b, p, e, y, yp);
    if (xp < yp || (xp == yp && cv_u64_less(x, y))) {
        uvec2 t = x; x = y; y = t;
        t = a; a = b; b = t;
        int tp = xp; xp = yp; yp = tp;
    }
    const uvec2 lhs = cv_u64_shift_left(x, 3u);
    const uvec2 rhs = ib_shift_jam(cv_u64_shift_left(y, 3u), uint(xp - yp));
    const uvec2 result = ib_negative(a, p, e) == ib_negative(b, p, e)
        ? cv_u64_add(lhs, rhs) : cv_u64_subtract(lhs, rhs);
    return ib_pack(uvec4(result, 0u, 0u), xp - 3,
        !cv_u64_is_zero(result) && ib_negative(a, p, e), p, e);
}
uvec2 ib_subtract(uvec2 a, uvec2 b, uint p, uint e) { return ib_add(a, ib_negate(b, p, e), p, e); }
uvec2 ib_multiply(uvec2 a, uvec2 b, uint p, uint e) {
    if (ib_is_nan(a, p, e) || ib_is_nan(b, p, e)) return ib_nan(p, e);
    const bool sign = ib_negative(a, p, e) != ib_negative(b, p, e);
    if (ib_is_inf(a, p, e) || ib_is_inf(b, p, e))
        return ib_is_zero(a, p, e) || ib_is_zero(b, p, e) ? ib_nan(p, e) : ib_infinity(sign, p, e);
    uvec2 x, y; int xp, yp; ib_decode(a, p, e, x, xp); ib_decode(b, p, e, y, yp);
    return ib_pack(cv_u64_multiply(x, y), xp + yp, sign, p, e);
}
uvec2 ib_divide(uvec2 a, uvec2 b, uint p, uint e) {
    if (ib_is_nan(a, p, e) || ib_is_nan(b, p, e)) return ib_nan(p, e);
    const bool sign = ib_negative(a, p, e) != ib_negative(b, p, e);
    if ((ib_is_inf(a, p, e) && ib_is_inf(b, p, e)) || (ib_is_zero(a, p, e) && ib_is_zero(b, p, e))) return ib_nan(p, e);
    if (ib_is_inf(a, p, e) || ib_is_zero(b, p, e)) return ib_infinity(sign, p, e);
    if (ib_is_zero(a, p, e) || ib_is_inf(b, p, e)) return sign ? ib_sign_mask(p, e) : uvec2(0u);
    uvec2 x, y; int xp, yp; ib_normalized(a, p, e, x, xp); ib_normalized(b, p, e, y, yp);
    if (p == 53u) {
        // With a normalized 53-bit divisor, radix-256 quotient estimation
        // needs one native 32-bit divide and at most one downward correction.
        // Unlike the generic 128/64 divider, no indexed limb arrays are used.
        uvec2 quotient = uvec2(0u), remainder = x;
        if (!cv_u64_less(x, y)) { quotient.x = 1u; remainder = cv_u64_subtract(x, y); }
        for (uint digit = 0u; digit < 7u; ++digit) {
            const uvec2 numerator = cv_u64_shift_left(remainder, 8u);
            uint part = numerator.y / y.y;
            uint high, low; umulExtended(y.x, part, high, low);
            uvec2 product = uvec2(low, y.y * part + high);
            if (cv_u64_less(numerator, product)) {
                --part; product = cv_u64_subtract(product, y);
            }
            remainder = cv_u64_subtract(numerator, product);
            quotient = cv_u64_shift_left(quotient, 8u) | uvec2(part, 0u);
        }
        quotient.x |= cv_u64_is_zero(remainder) ? 0u : 1u;
        return ib_pack(uvec4(quotient, 0u, 0u), xp - yp - 56, sign, p, e);
    }
    const uvec4 numerator = ib_shift_left(x, p + 2u);
    uvec2 quotient, remainder; bool overflow;
    cv_u128_divide_u64_base16_floor(numerator, y, quotient, remainder, overflow);
    quotient.x |= cv_u64_is_zero(remainder) ? 0u : 1u;
    return ib_pack(uvec4(quotient, 0u, 0u), xp - yp - int(p + 2u), sign, p, e);
}
uvec2 ib_sqrt(uvec2 value, uint p, uint e) {
    if (ib_is_nan(value, p, e) || (ib_negative(value, p, e) && !ib_is_zero(value, p, e))) return ib_nan(p, e);
    if (ib_is_inf(value, p, e) || ib_is_zero(value, p, e)) return value;
    uvec2 x; int xp; ib_normalized(value, p, e, x, xp);
    const int leading = xp + int(p - 1u);
    const int odd = leading & 1;
    const uvec4 target = ib_shift_left(x, p - 1u + uint(odd) + 6u);
    // The normalized radicand has exactly 2*(p+3) bits. Its partial
    // remainder fits in p+5 bits, so a 128-bit remainder and a 64-step
    // generic square root are unnecessary (p is either 24 or 53).
    uvec2 root = uvec2(0u), remainder = uvec2(0u);
    for (int pair_index = int(p) + 2; pair_index >= 0; --pair_index) {
        const uint offset = uint(pair_index) * 2u;
        remainder = cv_u64_shift_left(remainder, 2u);
        remainder.x |= (target[offset >> 5u] >> (offset & 31u)) & 3u;
        const uvec2 trial = cv_u64_shift_left(root, 2u) | ib_one();
        root = cv_u64_shift_left_one(root);
        if (!cv_u64_less(remainder, trial)) {
            remainder = cv_u64_subtract(remainder, trial);
            root.x |= 1u;
        }
    }
    root.x |= cv_u64_is_zero(remainder) ? 0u : 1u;
    return ib_pack(uvec4(root, 0u, 0u), (leading - odd) / 2 - int(p - 1u) - 3, false, p, e);
}

void ib_square256(uvec4 value, out uvec4 low, out uvec4 high) {
    low = cv_u64_multiply(value.xy, value.xy);
    high = cv_u64_multiply(value.zw, value.zw);
    const uvec4 cross = cv_u64_multiply(value.xy, value.zw);
    for (uint i = 0u; i < 2u; ++i) {
        const uvec4 previous = low;
        low = cv_u128_add(low, uvec4(0u, 0u, cross.xy));
        high = cv_u128_add(high, uvec4(cross.zw, 0u, 0u));
        if (cv_u128_less(low, previous)) high = cv_u128_add(high, uvec4(1u, 0u, 0u, 0u));
    }
}
// Independently selectable, exact arithmetic experiments. Defaults retain the
// production graph; the host specializes these once when creating pipelines.
layout(constant_id = 20) const uint speed_log_prefix = 0u;
layout(constant_id = 21) const uint speed_div_reciprocal = 0u;
layout(constant_id = 26) const uint speed_aligned16 = 0u;
layout(constant_id = 27) const uint speed_packed32 = 0u;
layout(constant_id = 29) const uint speed_grid_reuse = 0u;

uvec2 ib_log2(uvec2 value) {
    if (ib_is_nan(value, 53u, 11u) || (ib_negative(value, 53u, 11u) && !ib_is_zero(value, 53u, 11u))) return ib_nan(53u, 11u);
    if (ib_is_zero(value, 53u, 11u)) return ib_infinity(true, 53u, 11u);
    if (ib_is_inf(value, 53u, 11u)) return value;
    uvec2 mantissa; int power; ib_decode(value, 53u, 11u, mantissa, power);
    const int top = cv_u64_msb(mantissa);
    const int exponent = power + top;
    if (cv_u64_equal(mantissa, cv_u64_shift_left(ib_one(), uint(top))))
        return ib_pack(uvec4(uint(abs(exponent)), 0u, 0u, 0u), 0, exponent < 0, 53u, 11u);
    uvec4 normalized = ib_shift_left(mantissa, uint(127 - top));
    uvec4 fraction = uvec4(0u);
    const uvec4 integer_part = uvec4(0u, 0u, 0u, uint(abs(exponent)) << 16u);
    for (uint bit = 0u; bit < 112u; ++bit) {
        uvec4 low, high; ib_square256(normalized, low, high);
        if ((high.w & 0x80000000u) != 0u) {
            normalized = high;
            const uint target = 111u - bit;
            fraction[target >> 5u] |= 1u << (target & 31u);
        } else {
            normalized = (high << 1u) | (uvec4(low.w, high.xyz) >> 31u);
        }
        if ((speed_log_prefix != 0u && bit + 1u == speed_log_prefix) || bit == 63u || bit == 79u || bit == 95u) {
            // All remaining iterations only fill the uncomputed low bits.
            // If both endpoints round identically, that result is exactly
            // the original 112-iteration result, irrespective of the tail.
            // Cancellation close to log2(1) naturally keeps more iterations.
            const uvec4 tail = bit == 51u ? uvec4(0xffffffffu, 0xfffffffu, 0u, 0u)
                : bit == 55u ? uvec4(0xffffffffu, 0xffffffu, 0u, 0u)
                : bit == 59u ? uvec4(0xffffffffu, 0xfffffu, 0u, 0u)
                : bit == 63u ? uvec4(0xffffffffu, 0xffffu, 0u, 0u)
                : bit == 79u ? uvec4(0xffffffffu, 0u, 0u, 0u) : uvec4(0xffffu, 0u, 0u, 0u);
            const uvec4 magnitude = exponent < 0 ? cv_u128_subtract(integer_part, fraction) : cv_u128_add(integer_part, fraction);
            const uvec4 other = exponent < 0 ? cv_u128_subtract(magnitude, tail) : cv_u128_add(magnitude, tail);
            const uvec2 rounded = ib_pack(magnitude, -112, exponent < 0, 53u, 11u);
            if (cv_u64_equal(rounded, ib_pack(other, -112, exponent < 0, 53u, 11u))) return rounded;
        }
    }
    const uvec4 magnitude = exponent < 0 ? cv_u128_subtract(integer_part, fraction) : cv_u128_add(integer_part, fraction);
    return ib_pack(magnitude, -112, exponent < 0, 53u, 11u);
}

// Binary32 operations fit in one/two integer registers, including gradual
// underflow. Avoid inlining the general 128-bit packing/division machinery.
// The three low bits in addition are guard, round and sticky, not a change
// in precision or an approximate fixed-point representation.
uint b32_add(uint a, uint b) {
    uint ax = a & 0x7fffffffu, bx = b & 0x7fffffffu;
    if (ax == 0u && bx < 0x7f800000u) return bx == 0u ? a & b : b;
    if (bx == 0u && ax < 0x7f800000u) return a;
    if (ax >= 0x7f800000u || bx >= 0x7f800000u) {
        if (ax > 0x7f800000u || bx > 0x7f800000u ||
            (ax == bx && ((a ^ b) & 0x80000000u) != 0u)) return 0x7fc00000u;
        return ax == 0x7f800000u ? a : b;
    }
    if (ax < bx) { uint t = a; a = b; b = t; t = ax; ax = bx; bx = t; }
    int exponent = int(max(ax >> 23u, 1u));
    const uint distance = uint(exponent) - max(bx >> 23u, 1u);
    const uint x = ((ax & 0x007fffffu) | (ax >= 0x00800000u ? 0x00800000u : 0u)) << 3u;
    uint y = ((bx & 0x007fffffu) | (bx >= 0x00800000u ? 0x00800000u : 0u)) << 3u;
    if (distance >= 32u) y = 1u;
    else if (distance != 0u) y = (y >> distance) | ((y << (32u - distance)) != 0u ? 1u : 0u);
    uint sum = ((a ^ b) & 0x80000000u) == 0u ? x + y : x - y;
    if (sum == 0u) return 0u;
    const int shift = max(findMSB(sum) - 26, 1 - exponent);
    exponent += shift;
    if (exponent >= 255) return (a & 0x80000000u) | 0x7f800000u;
    if (shift > 0) sum = (sum >> 1u) | (sum & 1u);
    else sum <<= uint(-shift);
    uint rounded = (sum >> 3u) + ((sum & 7u) > 4u || ((sum & 7u) == 4u && (sum & 8u) != 0u) ? 1u : 0u);
    // Addition instead of OR intentionally propagates a rounding carry into
    // the exponent, including the largest finite -> infinity boundary.
    return (a & 0x80000000u) | (uint(exponent - 1) << 23u) + rounded;
}
uint b32_sub(uint a, uint b) { return b32_add(a, b ^ 0x80000000u); }
void b32_normalized(uint magnitude, out uint mantissa, out int exponent) {
    exponent = int(magnitude >> 23u);
    mantissa = magnitude & 0x007fffffu;
    if (exponent == 0) {
        const int shift = 23 - findMSB(mantissa);
        mantissa <<= uint(shift); exponent = 1 - shift;
    } else mantissa |= 0x00800000u;
}
uint ib_sqrt48_floor(uvec2 target, out uint remainder) {
    uint root = 0u; remainder = 0u;
    for (int pair_index = 23; pair_index >= 0; --pair_index) {
        const uint offset = uint(pair_index) * 2u;
        const uint digit = offset >= 32u ? target.y >> (offset - 32u) : target.x >> offset;
        remainder = (remainder << 2u) | (digit & 3u);
        const uint trial = (root << 2u) | 1u;
        root <<= 1u;
        if (remainder >= trial) { remainder -= trial; root |= 1u; }
    }
    return root;
}
uint b32_sqrt(uint a) {
    const uint magnitude = a & 0x7fffffffu;
    if (magnitude == 0u) return a;
    if ((a & 0x80000000u) != 0u || magnitude > 0x7f800000u) return 0x7fc00000u;
    if (magnitude == 0x7f800000u) return a;
    uint mantissa; int exponent; b32_normalized(magnitude, mantissa, exponent);
    exponent -= 127;
    const int odd = exponent & 1;
    const uvec2 target = cv_u64_shift_left(uvec2(mantissa, 0u), uint(23 + odd));
    // Normalize into [1,4), seed an inverse root, then reconstruct the root.
    // The seed table is floor(sqrt(2^83 / ((0x840000+i*0x80000)<<odd))).
    const uint seeds[32] = uint[32](
        1057347856u, 1026693557u, 998559613u, 972618566u,
        948599585u, 926276468u, 905458608u, 885984104u,
        867714428u, 850530263u, 834328202u, 819018127u,
        804521086u, 790767575u, 777696136u, 765252195u,
        747657839u, 725981976u, 706088273u, 687745183u,
        670761199u, 654976372u, 640255922u, 626485368u,
        613566756u, 601415716u, 589959129u, 579133272u,
        568882315u, 559157114u, 549914211u, 541115016u);
    uint reciprocal = seeds[(uint(odd) << 4u) | ((mantissa >> 19u) & 15u)];
    const uint argument = mantissa << uint(6 + odd);
    for (uint iteration = 0u; iteration < 3u; ++iteration) {
        uint high, low; umulExtended(reciprocal, reciprocal, high, low);
        const uint square = (low >> 30u) | (high << 2u);
        umulExtended(argument, square, high, low);
        const uint term = (3u << 30u) - ((low >> 29u) | (high << 3u));
        umulExtended(reciprocal, term, high, low);
        reciprocal = (low >> 31u) | (high << 1u);
    }
    uint high, low; umulExtended(argument, reciprocal, high, low);
    uint root = high >> 4u;
    // Across all 2^24 normalized mantissa/parity combinations the candidate
    // differs from floor(sqrt(target)) by at most one. Exact squared-product
    // comparisons correct it, so the approximation cannot select the answer.
    umulExtended(root, root, high, low);
    if (cv_u64_less(target, uvec2(low, high))) --root;
    else {
        umulExtended(root + 1u, root + 1u, high, low);
        if (!cv_u64_less(target, uvec2(low, high))) ++root;
    }
    umulExtended(root, root, high, low);
    const uint remainder = cv_u64_subtract(target, uvec2(low, high)).x;
    root += remainder > root ? 1u : 0u;
    return (uint((exponent - odd) / 2 + 126) << 23u) + root;
}
uint b32_mul(uint a, uint b) {
    const uint ax = a & 0x7fffffffu, bx = b & 0x7fffffffu;
    const uint sign = (a ^ b) & 0x80000000u;
    if ((ax == 0u || bx == 0u) && ax < 0x7f800000u && bx < 0x7f800000u) return sign;
    if (ax >= 0x7f800000u || bx >= 0x7f800000u)
        return ax > 0x7f800000u || bx > 0x7f800000u || ax == 0u || bx == 0u ? 0x7fc00000u : sign | 0x7f800000u;
    uint x, y; int xe, ye; b32_normalized(ax, x, xe); b32_normalized(bx, y, ye);
    uint high, low;
    umulExtended(x, y, high, low);
    const uint extra = high >> 15u;
    const int exponent = xe + ye - 127 + int(extra);
    if (exponent >= 255) return sign | 0x7f800000u;
    const uint shift = 23u + extra;
    if (exponent <= 0) return sign | cv_u64_shift_right_rne(uvec2(low, high), shift + uint(1 - exponent)).x;
    uint rounded = (low >> shift) | (high << (32u - shift));
    const uint remainder = low & ((1u << shift) - 1u), midpoint = 1u << (shift - 1u);
    rounded += remainder > midpoint || (remainder == midpoint && (rounded & 1u) != 0u) ? 1u : 0u;
    return sign | (uint(exponent - 1) << 23u) + rounded;
}
uint b32_div(uint a, uint b) {
    const uint ax = a & 0x7fffffffu, bx = b & 0x7fffffffu;
    const uint sign = (a ^ b) & 0x80000000u;
    if (ax == 0u && bx != 0u && bx < 0x7f800000u) return sign;
    if (ax >= 0x7f800000u || bx >= 0x7f800000u || bx == 0u) {
        if (ax > 0x7f800000u || bx > 0x7f800000u || ax == bx) return 0x7fc00000u;
        return bx == 0x7f800000u ? sign : sign | 0x7f800000u;
    }
    uint x, y; int xe, ye; b32_normalized(ax, x, xe); b32_normalized(bx, y, ye);
    const bool less = x < y;
    const int exponent = xe - ye + 127 - (less ? 1 : 0);
    if (exponent >= 255) return sign | 0x7f800000u;
    if (exponent < -23) return sign;
    if (less) x <<= 1u;
    uint remainder = x - y, quotient = 1u;
    // Each remainder is < 2^24, allowing a radix-256 digit with a native
    // 32-bit integer division. Three digits give 24 bits plus one guard bit.
    // y is normalized into [2^23,2^24). This computes floor(2^32/y);
    // only y=2^23 divides 2^32 exactly. The high product is at most one
    // below floor(numerator/y), so one correction restores exact divmod.
    const uint reciprocal = speed_div_reciprocal != 0u
        ? 0xffffffffu / y + uint(y == 0x800000u) : 0u;
    for (uint digit = 0u; digit < 3u; ++digit) {
        const uint numerator = remainder << 8u;
        uint part;
        if (speed_div_reciprocal != 0u) {
            uint low;
            umulExtended(numerator, reciprocal, part, low);
            remainder = numerator - part * y;
            const uint correction = uint(remainder >= y);
            part += correction;
            remainder -= correction * y;
        } else {
            part = numerator / y;
            remainder = numerator - part * y;
        }
        quotient = (quotient << 8u) | part;
    }
    const uint shift = uint(max(1, 2 - exponent));
    const uint discarded = quotient & ((1u << shift) - 1u), midpoint = 1u << (shift - 1u);
    const uint rounded = (quotient >> shift) + (discarded > midpoint ||
        (discarded == midpoint && (remainder != 0u || ((quotient >> shift) & 1u) != 0u)) ? 1u : 0u);
    return sign | (uint(max(0, exponent - 1)) << 23u) + rounded;
}
uint b32_abs(uint a) { return a & 0x7fffffffu; }
uint b32_neg(uint a) { return a ^ 0x80000000u; }
bool b32_eq(uint a, uint b) {
    return (a & 0x7fffffffu) <= 0x7f800000u && (b & 0x7fffffffu) <= 0x7f800000u &&
        (a == b || ((a | b) & 0x7fffffffu) == 0u);
}
bool b32_lt(uint a, uint b) {
    if ((a & 0x7fffffffu) > 0x7f800000u || (b & 0x7fffffffu) > 0x7f800000u ||
        ((a | b) & 0x7fffffffu) == 0u) return false;
    if (((a ^ b) & 0x80000000u) != 0u) return (a & 0x80000000u) != 0u;
    return (a & 0x80000000u) != 0u ? a > b : a < b;
}
uint b32_from_q32(uvec2 a) { return ib_from_q32(a, 24u, 8u).x; }
uint b32_from_uint(uint a) { return ib_pack(uvec4(a, 0u, 0u, 0u), 0, false, 24u, 8u).x; }
uvec2 b32_to_q32(uint a) { return ib_to_q32(uvec2(a, 0u), 24u, 8u); }
uvec2 b64_from_b32(uint a) {
    const uint magnitude = a & 0x7fffffffu, sign = a & 0x80000000u;
    if (magnitude == 0u) return uvec2(0u, sign);
    if (magnitude >= 0x7f800000u)
        return magnitude == 0x7f800000u ? uvec2(0u, sign | 0x7ff00000u) : uvec2(0u, 0x7ff80000u);
    uint mantissa; int exponent; b32_normalized(magnitude, mantissa, exponent);
    return uvec2(mantissa << 29u, sign | (uint(exponent + 896) << 20u) | ((mantissa & 0x007fffffu) >> 3u));
}
uint b32_from_b64(uvec2 a) {
    const uint sign = a.y & 0x80000000u;
    if ((a.y & 0x7ff00000u) == 0x7ff00000u)
        return (a.y & 0xfffffu) != 0u || a.x != 0u ? 0x7fc00000u : sign | 0x7f800000u;
    const int exponent = int((a.y >> 20u) & 2047u) - 896;
    if (exponent >= 255) return sign | 0x7f800000u;
    if (exponent <= 0) {
        if (exponent < -23) return sign;
        return sign | cv_u64_shift_right_rne(uvec2(a.x, (a.y & 0xfffffu) | 0x100000u), uint(30 - exponent)).x;
    }
    uint rounded = ((a.y & 0x000fffffu) << 3u) | (a.x >> 29u);
    const uint remainder = a.x & 0x1fffffffu;
    rounded += remainder > 0x10000000u || (remainder == 0x10000000u && (rounded & 1u) != 0u) ? 1u : 0u;
    return sign | (uint(exponent) << 23u) + rounded;
}
uvec2 b64_from_uint(uint a) { return ib_pack(uvec4(a, 0u, 0u, 0u), 0, false, 53u, 11u); }
uvec2 b64_add(uvec2 a, uvec2 b) {
    uvec2 ax = uvec2(a.x, a.y & 0x7fffffffu), bx = uvec2(b.x, b.y & 0x7fffffffu);
    if (cv_u64_is_zero(ax) && bx.y < 0x7ff00000u) return cv_u64_is_zero(bx) ? a & b : b;
    if (cv_u64_is_zero(bx) && ax.y < 0x7ff00000u) return a;
    if (ax.y >= 0x7ff00000u || bx.y >= 0x7ff00000u) {
        if (ib_is_nan(a, 53u, 11u) || ib_is_nan(b, 53u, 11u) ||
            (cv_u64_equal(ax, bx) && ((a.y ^ b.y) & 0x80000000u) != 0u)) return uvec2(0u, 0x7ff80000u);
        return ax.y == 0x7ff00000u ? a : b;
    }
    if (cv_u64_less(ax, bx)) { uvec2 t = a; a = b; b = t; t = ax; ax = bx; bx = t; }
    int exponent = int(max(ax.y >> 20u, 1u));
    const uint distance = uint(exponent) - max(bx.y >> 20u, 1u);
    const uvec2 x = cv_u64_shift_left(uvec2(ax.x, (ax.y & 0xfffffu) | (ax.y >= 0x100000u ? 0x100000u : 0u)), 3u);
    const uvec2 y = ib_shift_jam(cv_u64_shift_left(uvec2(bx.x, (bx.y & 0xfffffu) | (bx.y >= 0x100000u ? 0x100000u : 0u)), 3u), distance);
    uvec2 sum = ((a.y ^ b.y) & 0x80000000u) == 0u ? cv_u64_add(x, y) : cv_u64_subtract(x, y);
    if (cv_u64_is_zero(sum)) return uvec2(0u);
    const int shift = max(cv_u64_msb(sum) - 55, 1 - exponent);
    exponent += shift;
    if (exponent >= 2047) return uvec2(0u, (a.y & 0x80000000u) | 0x7ff00000u);
    sum = shift > 0 ? ib_shift_jam(sum, 1u) : cv_u64_shift_left(sum, uint(-shift));
    uvec2 rounded = cv_u64_shift_right(sum, 3u);
    if ((sum.x & 7u) > 4u || ((sum.x & 7u) == 4u && (sum.x & 8u) != 0u)) rounded = cv_u64_add(rounded, ib_one());
    return cv_u64_add(uvec2(0u, uint(exponent - 1) << 20u), rounded) | uvec2(0u, a.y & 0x80000000u);
}
uvec2 b64_sub(uvec2 a, uvec2 b) { return b64_add(a, b ^ uvec2(0u, 0x80000000u)); }
uvec2 b64_mul(uvec2 a, uvec2 b) {
    const uvec2 ax = uvec2(a.x, a.y & 0x7fffffffu), bx = uvec2(b.x, b.y & 0x7fffffffu);
    const uvec2 sign = uvec2(0u, (a.y ^ b.y) & 0x80000000u);
    if (ax.y >= 0x7ff00000u || bx.y >= 0x7ff00000u) {
        if (ib_is_nan(a, 53u, 11u) || ib_is_nan(b, 53u, 11u) || cv_u64_is_zero(ax) || cv_u64_is_zero(bx))
            return uvec2(0u, 0x7ff80000u);
        return sign | uvec2(0u, 0x7ff00000u);
    }
    if (cv_u64_is_zero(ax) || cv_u64_is_zero(bx)) return sign;
    uvec2 x, y; int xp, yp; ib_normalized(a, 53u, 11u, x, xp); ib_normalized(b, 53u, 11u, y, yp);
    const uvec4 product = cv_u64_multiply(x, y);
    const uint extra = product.w >> 9u;
    const int exponent = xp + yp + 104 + 1023 + int(extra);
    if (exponent >= 2047) return sign | uvec2(0u, 0x7ff00000u);
    const uint shift = 52u + extra;
    if (exponent <= 0) return sign | ib_round_shift(product, shift + uint(1 - exponent));
    uvec2 rounded = cv_u64_shift_right(product.xy, shift) | cv_u64_shift_left(product.zw, 64u - shift);
    const uvec2 midpoint = cv_u64_shift_left(ib_one(), shift - 1u);
    const uvec2 remainder = product.xy & cv_u64_subtract(cv_u64_shift_left(ib_one(), shift), ib_one());
    if (cv_u64_less(midpoint, remainder) || (cv_u64_equal(midpoint, remainder) && (rounded.x & 1u) != 0u))
        rounded = cv_u64_add(rounded, ib_one());
    return sign | cv_u64_add(uvec2(0u, uint(exponent - 1) << 20u), rounded);
}
uvec2 b64_div(uvec2 a, uvec2 b) { return ib_divide(a, b, 53u, 11u); }
uvec2 b64_sqrt(uvec2 a) { return ib_sqrt(a, 53u, 11u); }
bool b64_lt(uvec2 a, uvec2 b) { return ib_less(a, b, 53u, 11u); }
bool b32_lt_scaled_epsilon(uint value, uint scale) {
    // 1e-6 is strictly between 2^-20 and 2^-19. For a positive normal
    // scale its product can occupy only two binary32 exponent bins.
    // Values outside those bins can be classified without the binary64
    // product; values in or near the boundary retain the original graph.
    const uint scale_exponent = (scale >> 23u) & 255u;
    const uint value_exponent = (value >> 23u) & 255u;
    if (((value | scale) & 0x80000000u) == 0u && scale_exponent > 20u &&
        scale_exponent < 255u && value_exponent < 255u) {
        if (value_exponent < scale_exponent - 20u) return true;
        if (value_exponent > scale_exponent - 19u) return false;
    }
    return b64_lt(b64_from_b32(value), b64_mul(uvec2(0xa0b5ed8du, 0x3eb0c6f7u), b64_from_b32(scale)));
}
uint ib_mul_shift30(uint a, uint b) {
    uint high, low; umulExtended(a, b, high, low);
    return (low >> 30u) | (high << 2u);
}
uvec3 ib_square_times_u24(uint value, uint multiplier) {
    uint square_high, square_low; umulExtended(value, value, square_high, square_low);
    uint low_high, low_low; umulExtended(square_low, multiplier, low_high, low_low);
    uint high_high, high_low; umulExtended(square_high, multiplier, high_high, high_low);
    const uint middle = low_high + high_low;
    return uvec3(low_low, middle, high_high + (middle < low_high ? 1u : 0u));
}
uint b32_rsqrt_unit(uint a) {
    // Givens rotations use 1/sqrt(1+t*t), |t| <= 1. Exhaustively checked
    // against binary32(binary64(1)/sqrt(binary64(a))) at every one of the
    // 8,388,609 binary32 inputs in [1,2]. Outside that domain retain the
    // original mixed-precision graph.
    if (a < 0x3f800000u || a > 0x40000000u)
        return b32_from_b64(b64_div(uvec2(0u, 0x3ff00000u), b64_sqrt(b64_from_b32(a))));
    if (a == 0x3f800000u) return a;
    if (a == 0x40000000u) return 0x3f3504f3u;
    const uint mantissa = (a & 0x7fffffu) | 0x800000u;
    const uint seeds[16] = uint[16](
        1057347856u, 1026693557u, 998559613u, 972618566u,
        948599585u, 926276468u, 905458608u, 885984104u,
        867714428u, 850530263u, 834328202u, 819018127u,
        804521086u, 790767575u, 777696136u, 765252195u);
    uint estimate = seeds[(mantissa >> 19u) & 15u];
    const uint argument = mantissa << 7u;
    for (uint iteration = 0u; iteration < 3u; ++iteration) {
        const uint square = ib_mul_shift30(estimate, estimate);
        const uint term = (3u << 30u) - ib_mul_shift30(argument, square);
        uint high, low; umulExtended(estimate, term, high, low);
        estimate = (low >> 31u) | (high << 1u);
    }
    uint root = estimate >> 6u;
    // The Q30 Newton estimate is at most one integer from floor(sqrt(2^71/m))
    // over the ENTIRE domain (exhaustive verifier). Correct it by exact
    // 96-bit products, then compare the squared rounding midpoint. Thus the
    // approximation only supplies a seed and never determines the result.
    const uvec3 product = ib_square_times_u24(root, mantissa);
    if (product.z > 0x80u || (product.z == 0x80u && any(notEqual(product.xy, uvec2(0u))))) --root;
    else {
        const uvec3 next = ib_square_times_u24(root + 1u, mantissa);
        if (next.z < 0x80u || (next.z == 0x80u && all(equal(next.xy, uvec2(0u))))) ++root;
    }
    const uvec3 midpoint = ib_square_times_u24(2u * root + 1u, mantissa);
    if (midpoint.z < 0x200u || (midpoint.z == 0x200u && all(equal(midpoint.xy, uvec2(0u))) && (root & 1u) != 0u)) ++root;
    return (125u << 23u) + root;
}
#endif
