// Speed-specific fused arithmetic. Keep z*z wide until division and retain
// block-selected guard precision until the final /25, exponent and Q32 conversion.
bool square_divide_wide(uvec2 value, uvec2 pivot, uint extra_bits, out uvec2 term) {
    if (!l_less(l_zero, pivot) || extra_bits > 16u) return false;
    const uvec2 magnitude = cv_i64_magnitude(value);
    uvec4 product = cv_u64_multiply(magnitude, magnitude);
    if (extra_bits != 0u) {
        if ((product.w >> (32u - extra_bits)) != 0u) return false;
        product = (product << extra_bits) |
            (uvec4(0u, product.xyz) >> (32u - extra_bits));
    }
    uvec2 remainder;
    bool overflow;
    if (!cv_u128_divide_u64_base16_floor(product, pivot, term, remainder, overflow) || overflow)
        return false;
    const uvec2 complement = cv_u64_subtract(pivot, remainder);
    if (cv_u64_less(complement, remainder) ||
        (cv_u64_equal(complement, remainder) && (term.x & 1u) != 0u)) {
        const uvec2 incremented = cv_u64_add(term, uvec2(1u, 0u));
        if (cv_u64_less(incremented, term)) return false;
        term = incremented;
    }
    return !cv_i64_negative(term);
}

bool quadratic_average_to_public(uvec2 sum, int exponent, out uvec2 output_value) {
    if (cv_u64_is_zero(sum)) { output_value = q_zero; return true; }
    uvec4 numerator = uvec4(sum, 0u, 0u);
    uvec2 denominator = uvec2(element_count, 0u);
    if (exponent >= 0) {
        const uint shift = uint(exponent);
        if (shift >= 68u) return false;
        if (shift >= 64u) {
            if (cv_u64_msb(sum) + int(shift - 64u) >= 64) return false;
            numerator = uvec4(0u, 0u, cv_u64_shift_left(sum, shift - 64u));
        } else if (shift != 0u) {
            numerator = uvec4(cv_u64_shift_left(sum, shift), cv_u64_shift_right(sum, 64u-shift));
        }
    } else {
        const uint shift = uint(-(exponent + 1)) + 1u;
        if (shift >= 60u) { output_value = q_zero; return true; }
        denominator = cv_u64_shift_left(denominator, shift);
    }
    uvec2 quotient, remainder;
    bool overflow;
    if (!cv_u128_divide_u64_base16_floor(numerator, denominator, quotient, remainder, overflow) ||
        overflow || cv_i64_negative(quotient)) return false;
    const uint shift = uint(max(0, cv_u64_msb(quotient) - 23));
    bool round_up;
    if (shift == 0u) {
        const uvec2 complement = cv_u64_subtract(denominator, remainder);
        round_up = cv_u64_less(complement, remainder) ||
            (cv_u64_equal(complement, remainder) && (quotient.x & 1u) != 0u);
    } else {
        const uvec2 retained = cv_u64_shift_right(quotient, shift);
        const uvec2 tail = cv_u64_subtract(quotient, cv_u64_shift_left(retained, shift));
        const uvec2 half_way = cv_u64_shift_left(uvec2(1u, 0u), shift - 1u);
        round_up = cv_u64_less(half_way, tail) ||
            (cv_u64_equal(half_way, tail) && (!cv_u64_is_zero(remainder) || (retained.x & 1u) != 0u));
        quotient = retained;
    }
    if (round_up) quotient = cv_u64_add(quotient, uvec2(1u, 0u));
    output_value = cv_u64_shift_left(quotient, shift);
    return !cv_i64_negative(output_value);
}
