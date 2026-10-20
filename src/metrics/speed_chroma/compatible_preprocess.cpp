#include "metrics/speed_chroma/compatible_preprocess.hpp"
#include <array>
#include <limits>

namespace crossvmaf::metrics::speed_chroma::compatible {
namespace {
using B32 = integer_binary::Binary32;
using B64 = integer_binary::Binary64;

int mirror(int value, int size) noexcept {
    if (value < 0)
        return -value;
    if (value >= size)
        return 2 * size - value - 2;
    return value;
}
constexpr std::array<std::uint32_t, 9> antialias_q32{324909248, 425645824, 516207552,
                                                     579548672, 602344640, 579548672,
                                                     516207552, 425645824, 324909248};
constexpr std::array<std::uint32_t, 3> local_q32{714590272, 2865786624U, 714590272};
} // namespace

Result<std::vector<B32>> preprocess(const PlaneView &plane, const Dimensions &dimensions,
                                    const Config &config, std::uint8_t bit_depth) {
    if (bit_depth != 8 && bit_depth != 10 && bit_depth != 12 && bit_depth != 16)
        return Result<std::vector<B32>>::failure(
            {ErrorCode::unsupported_format, "Unsupported Speed Chroma bit depth"});
    const std::size_t bytes = bit_depth == 8 ? 1 : 2;
    if (plane.data == nullptr || plane.stride_bytes < dimensions.original_width * bytes)
        return Result<std::vector<B32>>::failure(
            {ErrorCode::invalid_argument, "Invalid Speed Chroma plane"});
    const std::uint32_t maximum = (std::uint32_t{1} << bit_depth) - 1;
    const auto load_raw = [&](std::uint32_t row, std::uint32_t column) {
        const auto *p =
            plane.data + std::size_t{row} * plane.stride_bytes + std::size_t{column} * bytes;
        const auto low = std::to_integer<std::uint32_t>(p[0]);
        return bytes == 1 ? low : low | (std::to_integer<std::uint32_t>(p[1]) << 8);
    };
    if (bit_depth != 8 && bit_depth != 16) {
        for (std::uint32_t row = 0; row < dimensions.original_height; ++row)
            for (std::uint32_t column = 0; column < dimensions.original_width; ++column)
                if (load_raw(row, column) > maximum)
                    return Result<std::vector<B32>>::failure(
                        {ErrorCode::invalid_argument, "Speed Chroma sample exceeds bit depth"});
    }
    const auto normalized = [&](std::uint32_t row, std::uint32_t column) {
        const std::int64_t value = static_cast<std::int64_t>(load_raw(row, column)) -
                                   (std::int64_t{128} << (bit_depth - 8));
        return B32::from_scaled(numeric::detail::magnitude(value), 8 - bit_depth, value < 0);
    };
    const bool identity = dimensions.original_width == dimensions.scaled_width &&
                          dimensions.original_height == dimensions.scaled_height;
    const auto xs = identity ? std::vector<AxisSample>{}
                             : axis_samples(dimensions.original_width, dimensions.scaled_width,
                                            config.prescale_method);
    const auto ys = identity ? std::vector<AxisSample>{}
                             : axis_samples(dimensions.original_height, dimensions.scaled_height,
                                            config.prescale_method);
    const auto scaled = [&](std::uint32_t row, std::uint32_t column) {
        if (identity)
            return normalized(row, column);
        const auto &x = xs[column];
        const auto &y = ys[row];
        if (config.prescale_method == PrescaleMethod::nearest)
            return normalized(y.source_index, x.source_index);
        const B32 dx = B32::from_bits(x.fraction_bits), dy = B32::from_bits(y.fraction_bits);
        const B32 ix = B32(1) - dx, iy = B32(1) - dy;
        // Preserve the four source terms and left-to-right additions upstream.
        return ((iy * ix * normalized(y.source_index, x.source_index) +
                 iy * dx * normalized(y.source_index, x.second_index)) +
                dy * ix * normalized(y.second_index, x.source_index)) +
               dy * dx * normalized(y.second_index, x.second_index);
    };
    const auto count = std::size_t{dimensions.operating_width} * dimensions.operating_height;
    std::vector<B32> decimated(count), vertical(count), output(count);
    std::array<B32, 9> aa;
    std::array<B32, 3> local;
    for (std::size_t i = 0; i < aa.size(); ++i)
        aa[i] = B32::from_q32(antialias_q32[i]);
    for (std::size_t i = 0; i < local.size(); ++i)
        local[i] = B32::from_q32(local_q32[i]);
    for (std::uint32_t row = 0; row < dimensions.operating_height; ++row) {
        for (std::uint32_t column = 0; column < dimensions.operating_width; ++column) {
            B32 horizontal_sum{};
            for (unsigned x = 0; x < 9; ++x) {
                const auto sx =
                    static_cast<std::uint32_t>(mirror(static_cast<int>(column * 16 + x) - 4,
                                                      static_cast<int>(dimensions.scaled_width)));
                B32 vertical_sum{};
                for (unsigned y = 0; y < 9; ++y) {
                    const auto sy = static_cast<std::uint32_t>(
                        mirror(static_cast<int>(row * 16 + y) - 4,
                               static_cast<int>(dimensions.scaled_height)));
                    vertical_sum += aa[y] * scaled(sy, sx);
                }
                horizontal_sum += aa[x] * vertical_sum;
            }
            decimated[std::size_t{row} * dimensions.operating_width + column] = horizontal_sum;
        }
    }
    for (std::uint32_t row = 0; row < dimensions.operating_height; ++row)
        for (std::uint32_t column = 0; column < dimensions.operating_width; ++column) {
            B32 sum{};
            for (unsigned tap = 0; tap < 3; ++tap) {
                const auto y = mirror(static_cast<int>(row + tap) - 1,
                                      static_cast<int>(dimensions.operating_height));
                sum += local[tap] * decimated[std::size_t(y) * dimensions.operating_width + column];
            }
            vertical[std::size_t{row} * dimensions.operating_width + column] = sum;
        }
    for (std::uint32_t row = 0; row < dimensions.operating_height; ++row)
        for (std::uint32_t column = 0; column < dimensions.operating_width; ++column) {
            B32 sum{};
            for (unsigned tap = 0; tap < 3; ++tap) {
                const auto x = mirror(static_cast<int>(column + tap) - 1,
                                      static_cast<int>(dimensions.operating_width));
                sum += local[tap] *
                       vertical[std::size_t{row} * dimensions.operating_width + std::size_t(x)];
            }
            const auto index = std::size_t{row} * dimensions.operating_width + column;
            output[index] = decimated[index] - sum;
        }
    return Result<std::vector<B32>>::success(std::move(output));
}
} // namespace crossvmaf::metrics::speed_chroma::compatible
