uvec2 upstream_mean_divide(uvec2 sum, uint count) {
    if (cv_u64_is_zero(sum)) return q_zero;
    const bool negative = cv_i64_negative(sum);
    const uvec2 value = cv_i64_magnitude(sum);
    int exponent = cv_u64_msb(value) - findMSB(count);
    if (exponent >= 0
            ? cv_u64_less(value, cv_u64_shift_left(uvec2(count, 0u), uint(exponent)))
            : cv_u64_less(cv_u64_shift_left(value, uint(-exponent)), uvec2(count, 0u))) --exponent;
    const int shift = 23 - exponent;
    const uvec2 numerator = shift >= 0 ? cv_u64_shift_left(value, uint(shift)) : value;
    const uvec2 denominator = shift >= 0 ? uvec2(count, 0u)
        : cv_u64_shift_left(uvec2(count, 0u), uint(-shift));
    uvec2 significand, remainder;
    bool overflow;
    cv_u128_divide_u64_base16_floor(uvec4(numerator, 0u, 0u), denominator,
        significand, remainder, overflow);
    const uvec2 complement = cv_u64_subtract(denominator, remainder);
    if (cv_u64_less(complement, remainder) ||
        (cv_u64_equal(complement, remainder) && (significand.x & 1u) != 0u))
        significand = cv_u64_add(significand, uvec2(1u, 0u));
    const uvec2 raw = shift >= 0 ? cv_u64_shift_right_rne(significand, uint(shift))
        : cv_u64_shift_left(significand, uint(-shift));
    return negative ? cv_u64_negate(raw) : raw;
}
