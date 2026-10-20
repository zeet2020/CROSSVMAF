#ifndef CROSSVMAF_SPEED_BINARY32_PRODUCT_GLSL
#define CROSSVMAF_SPEED_BINARY32_PRODUCT_GLSL

// Integer-only RNE_Q32(RNE_binary32(lhs*rhs)). Do not round the wide
// product to Q32 first: that creates false binary32 midpoint ties.
uvec2 speed_binary32_multiply(uvec2 lhs, uvec2 rhs) {
    const bool negative = cv_i64_negative(lhs) != cv_i64_negative(rhs);
    const uvec4 product = cv_u64_multiply(cv_i64_magnitude(lhs), cv_i64_magnitude(rhs));
    if (all(equal(product, uvec4(0u)))) return uvec2(0u);
    if (product.w != 0u) return cv_i64_apply_magnitude_saturating(uvec2(0u), negative, true);
    const int highest = product.z != 0u ? 64 + findMSB(product.z)
        : product.y != 0u ? 32 + findMSB(product.y) : findMSB(product.x);
    const uint shift = uint(max(0, highest - 23));
    const uint word = shift >> 5u;
    const uint offset = shift & 31u;
    uint significand = product[word] >> offset;
    if (offset != 0u && word < 3u) significand |= product[word + 1u] << (32u - offset);
    if (shift != 0u) {
        const uint guard_index = shift - 1u;
        const uint guard_word = guard_index >> 5u;
        const uint guard_offset = guard_index & 31u;
        const bool guard = ((product[guard_word] >> guard_offset) & 1u) != 0u;
        bool sticky = false;
        for (uint i = 0u; i < 3u; ++i) {
            if (i < guard_word) sticky = sticky || product[i] != 0u;
        }
        if (guard_offset != 0u)
            sticky = sticky || (product[guard_word] & ((1u << guard_offset) - 1u)) != 0u;
        if (guard && (sticky || (significand & 1u) != 0u)) ++significand;
    }
    if (shift >= 32u && findMSB(significand) + int(shift - 32u) >= 64)
        return cv_i64_apply_magnitude_saturating(uvec2(0u), negative, true);
    const uvec2 raw = shift >= 32u
        ? cv_u64_shift_left(uvec2(significand, 0u), shift - 32u)
        : cv_u64_shift_right_rne(uvec2(significand, 0u), 32u - shift);
    return cv_i64_apply_magnitude_saturating(raw, negative, false);
}
#endif
