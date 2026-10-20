#include "metrics/speed_chroma/integer_binary.hpp"
#include <array>

namespace crossvmaf::metrics::speed_chroma::integer_binary {
namespace {
std::array<std::uint64_t, 4> square_wide(detail::UInt128 value) noexcept {
    std::array<std::uint64_t, 4> output{};
    const std::array<std::uint64_t, 2> parts{value.lo, value.hi};
    for (unsigned i = 0; i < 2; ++i) {
        for (unsigned j = 0; j < 2; ++j) {
            const auto product = numeric::detail::multiply_u64(parts[i], parts[j]);
            const unsigned index = i + j;
            const auto previous = output[index];
            output[index] += product.lo;
            std::uint64_t carry = output[index] < previous;
            const auto upper = output[index + 1];
            output[index + 1] += product.hi;
            const bool carry_product = output[index + 1] < upper;
            const auto before_carry = output[index + 1];
            output[index + 1] += carry;
            carry = carry_product || output[index + 1] < before_carry;
            for (unsigned k = index + 2; k < 4 && carry; ++k) {
                ++output[k];
                carry = output[k] == 0;
            }
        }
    }
    return output;
}
} // namespace

Binary64 log2(Binary64 value) noexcept {
    if (value.is_nan() || (value.negative() && !value.is_zero()))
        return Binary64::nan();
    if (value.is_zero())
        return Binary64::infinity(true);
    if (value.is_inf())
        return value;
    const auto decoded = value.decode();
    const unsigned top = 63U - std::countl_zero(decoded.mantissa);
    const int exponent = decoded.power + static_cast<int>(top);
    // Normalize exactly to [1,2) in unsigned Q1.127. Extract 112 logarithm
    // bits, retaining far more precision than binary64 even close to one.
    detail::UInt128 normalized = detail::shift_left(decoded.mantissa, 127U - top);
    detail::UInt128 fraction{};
    for (unsigned bit = 0; bit < 112; ++bit) {
        const auto product = square_wide(normalized);
        const bool at_least_two = (product[3] >> 63) != 0;
        if (at_least_two) {
            normalized = {product[3], product[2]};
            const unsigned target = 111 - bit;
            if (target >= 64)
                fraction.hi |= std::uint64_t{1} << (target - 64);
            else
                fraction.lo |= std::uint64_t{1} << target;
        } else {
            normalized = {(product[3] << 1) | (product[2] >> 63),
                          (product[2] << 1) | (product[1] >> 63)};
        }
    }
    const detail::UInt128 integer_part{
        static_cast<std::uint64_t>(exponent < 0 ? -exponent : exponent) << 48, 0};
    const auto magnitude = exponent < 0 ? numeric::detail::subtract(integer_part, fraction)
                                        : numeric::detail::add(integer_part, fraction);
    return Binary64::from_wide_scaled(magnitude, -112, exponent < 0);
}
} // namespace crossvmaf::metrics::speed_chroma::integer_binary
