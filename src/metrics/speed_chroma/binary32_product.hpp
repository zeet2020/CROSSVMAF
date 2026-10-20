#pragma once
#include "numeric/q32.hpp"
#include "numeric/rounding.hpp"
#include "numeric/uint128.hpp"
#include <bit>

namespace crossvmaf::metrics::speed_chroma::integer_binary32 {
// Integer-only evaluation of RNE_Q32(RNE_binary32(a*b)). The product is Q64
// until the binary32 rounding, rather than first rounding it to Q32.
[[nodiscard]] inline crossvmaf::numeric::Q32_32 multiply(crossvmaf::numeric::Q32_32 a,
                                                         crossvmaf::numeric::Q32_32 b) noexcept {
    namespace n = crossvmaf::numeric::detail;
    using Q = crossvmaf::numeric::Q32_32;
    const bool negative = (a.raw() < 0) != (b.raw() < 0);
    const auto p = n::multiply_u64(n::magnitude(a.raw()), n::magnitude(b.raw()));
    if ((p.hi | p.lo) == 0)
        return {};
    const unsigned highest = p.hi ? 127U - std::countl_zero(p.hi) : 63U - std::countl_zero(p.lo);
    if (highest >= 96U)
        return Q::from_raw(n::apply_sign_saturating(0, negative, true));
    const unsigned shift = highest > 23U ? highest - 23U : 0U;
    std::uint64_t retained{};
    bool greater = false, tie = false;
    if (shift == 0U)
        retained = p.lo;
    else if (shift < 64U) {
        retained = (p.lo >> shift) | (p.hi << (64U - shift));
        const auto tail = p.lo & ((std::uint64_t{1} << shift) - 1U);
        const auto halfway = std::uint64_t{1} << (shift - 1U);
        greater = tail > halfway;
        tie = tail == halfway;
    } else if (shift == 64U) {
        retained = p.hi;
        greater = p.lo > (std::uint64_t{1} << 63U);
        tie = p.lo == (std::uint64_t{1} << 63U);
    } else {
        const unsigned high_shift = shift - 64U;
        retained = p.hi >> high_shift;
        const auto tail = p.hi & ((std::uint64_t{1} << high_shift) - 1U);
        const auto halfway = std::uint64_t{1} << (high_shift - 1U);
        greater = tail > halfway || (tail == halfway && p.lo != 0U);
        tie = tail == halfway && p.lo == 0U;
    }
    if (greater || (tie && (retained & 1U)))
        ++retained;
    if (shift >= 32U && retained > (std::numeric_limits<std::uint64_t>::max() >> (shift - 32U)))
        return Q::from_raw(n::apply_sign_saturating(0, negative, true));
    const std::uint64_t raw =
        shift >= 32U ? retained << (shift - 32U) : n::shift_right_rne(retained, 32U - shift);
    return Q::from_raw(n::apply_sign_saturating(raw, negative));
}
} // namespace crossvmaf::metrics::speed_chroma::integer_binary32
