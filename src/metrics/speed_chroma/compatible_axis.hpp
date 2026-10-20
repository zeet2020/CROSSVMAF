#pragma once
#include "metrics/speed_chroma/integer_binary.hpp"
#include "metrics/speed_chroma/speed_chroma.hpp"
#include <vector>

namespace crossvmaf::metrics::speed_chroma::compatible {
struct AxisSample {
    std::uint32_t source_index{};
    std::uint32_t second_index{};
    std::uint32_t fraction_bits{};
    std::uint32_t reserved{};
};
namespace axis_detail {
using B32 = integer_binary::Binary32;
inline std::int64_t truncate(B32 value) noexcept {
    const auto decoded = value.decode();
    const auto magnitude = decoded.power >= 0     ? decoded.mantissa << decoded.power
                           : decoded.power <= -64 ? 0U
                                                  : decoded.mantissa >> -decoded.power;
    return value.negative() ? -static_cast<std::int64_t>(magnitude)
                            : static_cast<std::int64_t>(magnitude);
}
inline int mirror(int value, int size) noexcept {
    if (value < 0)
        return -value;
    if (value >= size)
        return 2 * size - value - 2;
    return value;
}
} // namespace axis_detail
inline std::vector<AxisSample> axis_samples(std::uint32_t source, std::uint32_t destination,
                                            PrescaleMethod method) {
    using B32 = integer_binary::Binary32;
    using B64 = integer_binary::Binary64;
    std::vector<AxisSample> result(destination);
    const B32 ratio = B32(source) / B32(destination);
    for (std::uint32_t i = 0; i < destination; ++i) {
        if (method == PrescaleMethod::nearest) {
            const auto index = static_cast<std::uint32_t>(axis_detail::truncate(B32(i) * ratio));
            result[i] = {index, index, 0, 0};
        } else {
            const B64 half = B64::from_bits(0x3fe0000000000000ULL);
            const B32 coordinate = (B64(i) + half) * B64(ratio) - half;
            const auto integer = axis_detail::truncate(coordinate);
            const bool fractional = B32(integer) != coordinate;
            const auto lower = integer - (coordinate.negative() && fractional ? 1 : 0);
            const auto upper = integer + (!coordinate.negative() && fractional ? 1 : 0);
            const auto first = static_cast<std::uint32_t>(
                axis_detail::mirror(static_cast<int>(lower), static_cast<int>(source)));
            const auto second = static_cast<std::uint32_t>(
                axis_detail::mirror(static_cast<int>(upper), static_cast<int>(source)));
            result[i] = {first, second, (coordinate - B32(first)).bits, 0};
        }
    }
    return result;
}

} // namespace crossvmaf::metrics::speed_chroma::compatible
