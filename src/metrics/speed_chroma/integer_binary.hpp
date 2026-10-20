#pragma once

#include "numeric/rounding.hpp"
#include "numeric/uint128.hpp"
#include <bit>
#include <concepts>
#include <cstdint>
#include <limits>
#include <type_traits>

namespace crossvmaf::metrics::speed_chroma::integer_binary {
namespace detail {
using numeric::detail::UInt128;

inline unsigned highest(UInt128 value) noexcept {
    return value.hi != 0 ? 127U - std::countl_zero(value.hi) : 63U - std::countl_zero(value.lo);
}

inline std::uint64_t shift_jam(std::uint64_t value, unsigned shift) noexcept {
    if (shift == 0)
        return value;
    if (shift >= 64)
        return value != 0;
    return (value >> shift) | ((value << (64 - shift)) != 0);
}

// The retained quotient must fit uint64. All callers normalize to <= 53 bits.
inline std::uint64_t round_shift(UInt128 value, unsigned shift) noexcept {
    if (shift == 0)
        return value.lo;
    if (shift > 128)
        return 0;
    if (shift == 128)
        return value.hi > (std::uint64_t{1} << 63) ||
               (value.hi == (std::uint64_t{1} << 63) && value.lo != 0);
    std::uint64_t retained, tail, halfway;
    bool greater, tie;
    if (shift < 64) {
        retained = (value.lo >> shift) | (value.hi << (64 - shift));
        tail = value.lo & ((std::uint64_t{1} << shift) - 1);
        halfway = std::uint64_t{1} << (shift - 1);
        greater = tail > halfway;
        tie = tail == halfway;
    } else if (shift == 64) {
        retained = value.hi;
        halfway = std::uint64_t{1} << 63;
        greater = value.lo > halfway;
        tie = value.lo == halfway;
    } else {
        const unsigned upper_shift = shift - 64;
        retained = value.hi >> upper_shift;
        tail = value.hi & ((std::uint64_t{1} << upper_shift) - 1);
        halfway = std::uint64_t{1} << (upper_shift - 1);
        greater = tail > halfway || (tail == halfway && value.lo != 0);
        tie = tail == halfway && value.lo == 0;
    }
    return retained + (greater || (tie && (retained & 1)));
}

inline UInt128 shift_left(std::uint64_t value, unsigned shift) noexcept {
    if (shift == 0)
        return {0, value};
    if (shift < 64)
        return {value >> (64 - shift), value << shift};
    return {value << (shift - 64), 0};
}

inline std::uint64_t sqrt_floor(UInt128 value, unsigned result_bits) noexcept {
    std::uint64_t low = 0;
    std::uint64_t high = std::uint64_t{1} << result_bits;
    while (low < high) {
        const auto middle = low + ((high - low) >> 1) + 1;
        if (numeric::detail::compare(numeric::detail::multiply_u64(middle, middle), value) <= 0)
            low = middle;
        else
            high = middle - 1;
    }
    return low;
}
} // namespace detail

// IEEE precision/exponent semantics implemented exclusively with integers.
// Storage is the interchange bit pattern; no native floating-point operations
// or conversions are used by this class.
template <unsigned Precision, unsigned ExponentBits> class Binary {
  public:
    using Storage = std::conditional_t<Precision == 24, std::uint32_t, std::uint64_t>;
    static constexpr unsigned fraction_bits = Precision - 1;
    static constexpr unsigned total_bits = Precision + ExponentBits;
    static constexpr int bias = (1 << (ExponentBits - 1)) - 1;
    static constexpr std::uint64_t fraction_mask = (std::uint64_t{1} << fraction_bits) - 1;
    static constexpr std::uint64_t exponent_mask = (std::uint64_t{1} << ExponentBits) - 1;
    static constexpr std::uint64_t sign_mask = std::uint64_t{1} << (total_bits - 1);
    static constexpr std::uint64_t hidden_bit = std::uint64_t{1} << fraction_bits;

    Storage bits{};

    Binary() = default;
    template <std::integral I> Binary(I value) noexcept {
        const bool sign = std::is_signed_v<I> && value < 0;
        const auto unsigned_value = static_cast<std::uint64_t>(value);
        *this = from_scaled(sign ? ~unsigned_value + 1U : unsigned_value, 0, sign);
    }
    template <unsigned P, unsigned E>
    Binary(Binary<P, E> value) noexcept : Binary(convert(value)) {}
    static Binary from_bits(Storage value) noexcept {
        Binary result;
        result.bits = value;
        return result;
    }
    static Binary from_scaled(std::uint64_t magnitude, int power, bool negative = false) noexcept {
        return pack({0, magnitude}, power, negative);
    }
    static Binary from_wide_scaled(detail::UInt128 magnitude, int power,
                                   bool negative = false) noexcept {
        return pack(magnitude, power, negative);
    }
    static Binary from_q32(std::int64_t value) noexcept {
        return from_scaled(numeric::detail::magnitude(value), -32, value < 0);
    }
    std::int64_t to_q32() const noexcept {
        if (is_nan())
            return 0;
        if (is_inf())
            return numeric::detail::apply_sign_saturating(0, negative(), true);
        const auto d = decode();
        const int shift = d.power + 32;
        if (shift >= 0) {
            if (shift >= 64 || d.mantissa > (std::numeric_limits<std::uint64_t>::max() >> shift))
                return numeric::detail::apply_sign_saturating(0, negative(), true);
            return numeric::detail::apply_sign_saturating(d.mantissa << shift, negative());
        }
        return numeric::detail::apply_sign_saturating(
            numeric::detail::shift_right_rne(d.mantissa, static_cast<unsigned>(-shift)),
            negative());
    }
    template <unsigned P, unsigned E> static Binary convert(Binary<P, E> value) noexcept {
        if (value.is_nan())
            return nan();
        if (value.is_inf())
            return infinity(value.negative());
        const auto decoded = value.decode();
        return from_scaled(decoded.mantissa, decoded.power, value.negative());
    }
    struct Decoded {
        std::uint64_t mantissa;
        int power;
    };
    Decoded decode() const noexcept {
        const auto exponent = (std::uint64_t{bits} >> fraction_bits) & exponent_mask;
        return {(std::uint64_t{bits} & fraction_mask) | (exponent != 0 ? hidden_bit : 0),
                static_cast<int>(exponent == 0 ? 1 : exponent) - bias -
                    static_cast<int>(fraction_bits)};
    }
    bool negative() const noexcept { return (std::uint64_t{bits} & sign_mask) != 0; }
    bool is_zero() const noexcept { return (std::uint64_t{bits} & ~sign_mask) == 0; }
    bool is_inf() const noexcept {
        return (std::uint64_t{bits} & ~sign_mask) == (exponent_mask << fraction_bits);
    }
    bool is_nan() const noexcept {
        return (std::uint64_t{bits} & ~sign_mask) > (exponent_mask << fraction_bits);
    }
    static Binary infinity(bool negative) noexcept {
        return from_bits(
            static_cast<Storage>((negative ? sign_mask : 0) | (exponent_mask << fraction_bits)));
    }
    static Binary nan() noexcept {
        return from_bits(
            static_cast<Storage>((exponent_mask << fraction_bits) | (hidden_bit >> 1)));
    }
    Binary operator-() const noexcept {
        return from_bits(static_cast<Storage>(std::uint64_t{bits} ^ sign_mask));
    }

    friend Binary abs(Binary value) noexcept {
        return from_bits(static_cast<Storage>(std::uint64_t{value.bits} & ~sign_mask));
    }
    friend bool operator==(Binary a, Binary b) noexcept {
        return !a.is_nan() && !b.is_nan() && (a.bits == b.bits || (a.is_zero() && b.is_zero()));
    }
    friend bool operator!=(Binary a, Binary b) noexcept { return !(a == b); }
    friend bool operator<(Binary a, Binary b) noexcept {
        if (a.is_nan() || b.is_nan() || (a.is_zero() && b.is_zero()))
            return false;
        if (a.negative() != b.negative())
            return a.negative();
        return a.negative() ? a.bits > b.bits : a.bits < b.bits;
    }
    friend bool operator>(Binary a, Binary b) noexcept { return b < a; }
    friend bool operator<=(Binary a, Binary b) noexcept { return a < b || a == b; }
    friend bool operator>=(Binary a, Binary b) noexcept { return b <= a; }

    friend Binary operator+(Binary a, Binary b) noexcept {
        if (a.is_nan() || b.is_nan())
            return nan();
        if (a.is_inf())
            return b.is_inf() && a.negative() != b.negative() ? nan() : a;
        if (b.is_inf())
            return b;
        if (a.is_zero() && b.is_zero())
            return a.negative() && b.negative() ? -Binary{} : Binary{};
        if (a.is_zero())
            return b;
        if (b.is_zero())
            return a;
        auto x = a.normalized(), y = b.normalized();
        if (x.power < y.power || (x.power == y.power && x.mantissa < y.mantissa)) {
            return b + a;
        }
        const std::uint64_t lhs = x.mantissa << 3;
        const std::uint64_t rhs =
            detail::shift_jam(y.mantissa << 3, static_cast<unsigned>(x.power - y.power));
        const std::uint64_t result = a.negative() == b.negative() ? lhs + rhs : lhs - rhs;
        return pack({0, result}, x.power - 3, result == 0 ? false : a.negative());
    }
    friend Binary operator-(Binary a, Binary b) noexcept { return a + (-b); }
    friend Binary operator*(Binary a, Binary b) noexcept {
        if (a.is_nan() || b.is_nan())
            return nan();
        const bool sign = a.negative() != b.negative();
        if (a.is_inf() || b.is_inf())
            return a.is_zero() || b.is_zero() ? nan() : infinity(sign);
        const auto x = a.decode(), y = b.decode();
        return pack(numeric::detail::multiply_u64(x.mantissa, y.mantissa), x.power + y.power, sign);
    }
    friend Binary operator/(Binary a, Binary b) noexcept {
        if (a.is_nan() || b.is_nan())
            return nan();
        const bool sign = a.negative() != b.negative();
        if ((a.is_inf() && b.is_inf()) || (a.is_zero() && b.is_zero()))
            return nan();
        if (a.is_inf() || b.is_zero())
            return infinity(sign);
        if (a.is_zero() || b.is_inf())
            return sign ? -Binary{} : Binary{};
        const auto x = a.normalized(), y = b.normalized();
        const auto numerator = detail::shift_left(x.mantissa, Precision + 2);
        std::uint64_t remainder{};
        bool overflow{};
        auto quotient =
            numeric::detail::divide_u128_u64(numerator, y.mantissa, &remainder, &overflow);
        quotient |= remainder != 0;
        return pack({0, quotient}, x.power - y.power - static_cast<int>(Precision + 2), sign);
    }
    friend Binary sqrt(Binary value) noexcept {
        if (value.is_nan() || (value.negative() && !value.is_zero()))
            return nan();
        if (value.is_inf() || value.is_zero())
            return value;
        const auto x = value.normalized();
        const int leading_exponent = x.power + static_cast<int>(fraction_bits);
        const int odd = leading_exponent & 1;
        const auto target =
            detail::shift_left(x.mantissa, fraction_bits + static_cast<unsigned>(odd) + 6);
        auto root = detail::sqrt_floor(target, Precision + 3);
        root |= numeric::detail::compare(numeric::detail::multiply_u64(root, root), target) != 0;
        return pack({0, root}, (leading_exponent - odd) / 2 - static_cast<int>(fraction_bits) - 3,
                    false);
    }
    Binary &operator+=(Binary value) noexcept { return *this = *this + value; }
    Binary &operator-=(Binary value) noexcept { return *this = *this - value; }
    Binary &operator*=(Binary value) noexcept { return *this = *this * value; }
    Binary &operator/=(Binary value) noexcept { return *this = *this / value; }

#define CROSSVMAF_BINARY_COMPOUND(OP)                                                              \
    template <unsigned P, unsigned E>                                                              \
        requires(P != Precision)                                                                   \
    Binary &operator OP## = (Binary<P, E> value) noexcept {                                        \
        using Common = std::conditional_t<(P > Precision), Binary<P, E>, Binary>;                  \
        return *this = Binary::convert(Common::convert(*this) OP Common::convert(value));          \
    }
    CROSSVMAF_BINARY_COMPOUND(+)
    CROSSVMAF_BINARY_COMPOUND(-)
    CROSSVMAF_BINARY_COMPOUND(*)
    CROSSVMAF_BINARY_COMPOUND(/)
#undef CROSSVMAF_BINARY_COMPOUND

  private:
    Decoded normalized() const noexcept {
        auto result = decode();
        if (result.mantissa != 0) {
            const int shift =
                static_cast<int>(fraction_bits) - (63 - std::countl_zero(result.mantissa));
            result.mantissa <<= shift;
            result.power -= shift;
        }
        return result;
    }
    static Binary pack(detail::UInt128 magnitude, int power, bool negative) noexcept {
        const auto sign = negative ? sign_mask : 0;
        if ((magnitude.hi | magnitude.lo) == 0)
            return from_bits(static_cast<Storage>(sign));
        const unsigned top = detail::highest(magnitude);
        int exponent = static_cast<int>(top) + power + bias;
        const bool subnormal = exponent <= 0;
        const int shift = subnormal ? 1 - bias - static_cast<int>(fraction_bits) - power
                                    : static_cast<int>(top) - static_cast<int>(fraction_bits);
        std::uint64_t significand =
            shift >= 0 ? detail::round_shift(magnitude, static_cast<unsigned>(shift))
                       : magnitude.lo << -shift;
        if (subnormal)
            exponent = significand >= hidden_bit ? 1 : 0;
        else if (significand >= (hidden_bit << 1)) {
            significand >>= 1;
            ++exponent;
        }
        if (exponent >= static_cast<int>(exponent_mask))
            return infinity(negative);
        return from_bits(static_cast<Storage>(
            sign | (std::uint64_t{static_cast<unsigned>(exponent)} << fraction_bits) |
            (significand & fraction_mask)));
    }
};

using Binary32 = Binary<24, 8>;
using Binary64 = Binary<53, 11>;
static_assert(sizeof(Binary32) == 4);
static_assert(sizeof(Binary64) == 8);

#define CROSSVMAF_BINARY_MIXED_ARITHMETIC(OP)                                                      \
    template <unsigned P, unsigned E, unsigned Q, unsigned F>                                      \
        requires(P != Q)                                                                           \
    inline Binary64 operator OP(Binary<P, E> a, Binary<Q, F> b) noexcept {                         \
        return Binary64::convert(a) OP Binary64::convert(b);                                       \
    }
CROSSVMAF_BINARY_MIXED_ARITHMETIC(+)
CROSSVMAF_BINARY_MIXED_ARITHMETIC(-)
CROSSVMAF_BINARY_MIXED_ARITHMETIC(*)
CROSSVMAF_BINARY_MIXED_ARITHMETIC(/)
#undef CROSSVMAF_BINARY_MIXED_ARITHMETIC

#define CROSSVMAF_BINARY_MIXED_COMPARISON(OP)                                                      \
    template <unsigned P, unsigned E, unsigned Q, unsigned F>                                      \
        requires(P != Q)                                                                           \
    inline bool operator OP(Binary<P, E> a, Binary<Q, F> b) noexcept {                             \
        return Binary64::convert(a) OP Binary64::convert(b);                                       \
    }
CROSSVMAF_BINARY_MIXED_COMPARISON(==)
CROSSVMAF_BINARY_MIXED_COMPARISON(!=)
CROSSVMAF_BINARY_MIXED_COMPARISON(<)
CROSSVMAF_BINARY_MIXED_COMPARISON(>)
CROSSVMAF_BINARY_MIXED_COMPARISON(<=)
CROSSVMAF_BINARY_MIXED_COMPARISON(>=)
#undef CROSSVMAF_BINARY_MIXED_COMPARISON

Binary64 log2(Binary64 value) noexcept;
} // namespace crossvmaf::metrics::speed_chroma::integer_binary
