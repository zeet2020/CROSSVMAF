#include "metrics/speed_chroma/compatible_statistics.hpp"
#include "metrics/speed_chroma/reference_math.hpp"
#include <algorithm>
#include <bit>
#include <limits>
#include <string>

namespace crossvmaf::metrics::speed_chroma::reference {
using Q = numeric::Q32_32;
using B32 = integer_binary::Binary32;
using numeric::detail::apply_sign_saturating;
using numeric::detail::magnitude;

Result<ChannelStatistics> estimate_parameters(const Dimensions &dimensions,
                                              std::span<const B32> samples, Q sigma_nn,
                                              ParameterDiagnostics *diagnostics) {
    if (dimensions.block_count == 0 || sigma_nn.raw() <= 0 || dimensions.truncated_width < 5 ||
        dimensions.truncated_height < 5 ||
        dimensions.truncated_width > dimensions.operating_width ||
        dimensions.truncated_height > dimensions.operating_height ||
        dimensions.truncated_width % 5 != 0 || dimensions.truncated_height % 5 != 0 ||
        dimensions.blocks_horizontal != dimensions.truncated_width / 5 ||
        dimensions.blocks_vertical != dimensions.truncated_height / 5 ||
        std::uint64_t{dimensions.blocks_horizontal} * dimensions.blocks_vertical !=
            dimensions.block_count ||
        dimensions.submatrix_width != dimensions.truncated_width - 4 ||
        dimensions.submatrix_height != dimensions.truncated_height - 4 ||
        std::uint64_t{dimensions.submatrix_width} * dimensions.submatrix_height !=
            dimensions.covariance_sample_count ||
        samples.size() != std::size_t{dimensions.operating_width} * dimensions.operating_height)
        return Result<ChannelStatistics>::failure(
            {ErrorCode::invalid_argument, "Invalid Speed Chroma statistics geometry"});
    const auto computed = compatible::estimate(dimensions, samples, B32::from_q32(sigma_nn.raw()));
    ChannelStatistics output{};
    output.singular = computed.singular;
    for (const auto value : computed.variances) {
        output.variances.push_back(Q::from_raw(value.to_q32()));
        output.variance_bits.push_back(value.bits);
    }
    for (const auto value : computed.entropies) {
        output.entropies.push_back(Q::from_raw(value.to_q32()));
        output.entropy_bits.push_back(value.bits);
    }
    if (diagnostics) {
        *diagnostics = {};
        diagnostics->covariance_sample_count = dimensions.covariance_sample_count;
        const auto convert = [](const auto &source, auto &destination) {
            for (const auto value : source)
                destination.push_back(Q::from_raw(value.to_q32()));
        };
        convert(computed.means, diagnostics->means);
        convert(computed.covariance, diagnostics->covariance);
        convert(computed.tridiagonal_diagonal, diagnostics->tridiagonal_diagonal);
        convert(computed.tridiagonal_subdiagonal, diagnostics->tridiagonal_subdiagonal);
    }
    return Result<ChannelStatistics>::success(std::move(output));
}

Result<ChannelStatistics> estimate_parameters(const Dimensions &dimensions,
                                              std::span<const std::int64_t> samples, Q sigma_nn,
                                              ParameterDiagnostics *diagnostics) {
    std::vector<B32> input;
    input.reserve(samples.size());
    for (const auto value : samples)
        input.push_back(B32::from_q32(value));
    return estimate_parameters(dimensions, input, sigma_nn, diagnostics);
}

Result<void> detail::estimate_parameters_with_workspace(const Dimensions &dimensions,
                                                        std::span<const std::int64_t> samples,
                                                        Q sigma_nn, ChannelStatistics &statistics,
                                                        std::vector<Q> &independent) noexcept {
    (void)independent;
    try {
        auto result = estimate_parameters(dimensions, samples, sigma_nn);
        if (!result)
            return Result<void>::failure(result.error());
        statistics = std::move(result).value();
        return Result<void>::success();
    } catch (const std::exception &error) {
        return Result<void>::failure({ErrorCode::invalid_state, error.what()});
    }
}
numeric::Q32_32 detail::absolute(numeric::Q32_32 value) noexcept {
    if (value.raw() >= 0)
        return value;
    if (value.raw() == std::numeric_limits<std::int64_t>::min()) {
        return Q::from_raw(std::numeric_limits<std::int64_t>::max());
    }
    return Q::from_raw(-value.raw());
}

numeric::Q32_32 detail::quantize_binary32(numeric::Q32_32 value) noexcept {
    if (value.raw() == 0)
        return value;
    const bool negative = value.raw() < 0;
    const std::uint64_t absolute_value = magnitude(value.raw());
    const unsigned highest_bit = 63U - std::countl_zero(absolute_value);
    if (highest_bit <= 23U)
        return value;
    const unsigned shift = highest_bit - 23U;
    std::uint64_t rounded = absolute_value >> shift;
    const std::uint64_t mask = (std::uint64_t{1} << shift) - 1U;
    const std::uint64_t remainder = absolute_value & mask;
    const std::uint64_t halfway = std::uint64_t{1} << (shift - 1U);
    if (remainder > halfway || (remainder == halfway && (rounded & 1U) != 0U)) {
        ++rounded;
    }
    const bool overflow = rounded > (std::numeric_limits<std::uint64_t>::max() >> shift);
    const std::uint64_t raw =
        overflow ? std::numeric_limits<std::uint64_t>::max() : rounded << shift;
    return Q::from_raw(apply_sign_saturating(raw, negative, overflow));
}

numeric::Q32_32 detail::binary32_add(numeric::Q32_32 lhs, numeric::Q32_32 rhs) noexcept {
    return quantize_binary32(Q::add_saturating(lhs, rhs));
}

numeric::Q32_32 detail::binary32_multiply(numeric::Q32_32 lhs, numeric::Q32_32 rhs) noexcept {
    return quantize_binary32(Q::multiply(lhs, rhs));
}

bool detail::binary32_divide(numeric::Q32_32 numerator, numeric::Q32_32 denominator,
                             numeric::Q32_32 &output) noexcept {
    const auto result = Q::divide(numerator, denominator);
    if (!result)
        return false;
    output = quantize_binary32(result.value());
    return true;
}

numeric::Q32_32 detail::from_u32(std::uint32_t value) noexcept {
    return Q::from_raw(static_cast<std::int64_t>(value) * Q::one_raw);
}

Result<numeric::Q32_32> detail::log2_checked(numeric::Q32_32 value, const char *label) noexcept {
    const auto result = Q::log2(value);
    if (!result) {
        return Result<Q>::failure(
            {ErrorCode::invalid_state, std::string("Speed Chroma log2 domain error in ") + label});
    }
    return Result<Q>::success(result.value());
}

Result<Q> channel_score(const Dimensions &dimensions, const ChannelStatistics &reference,
                        const ChannelStatistics &distorted, Q sigma_nn, Q nn_floor,
                        std::uint32_t mode, ChannelScoreDiagnostics *diagnostics) {
    if (mode != 5 || sigma_nn.raw() <= 0 || nn_floor.raw() < 0 || dimensions.block_count == 0 ||
        reference.entropies.size() != dimensions.block_count ||
        reference.variances.size() != dimensions.block_count ||
        distorted.entropies.size() != dimensions.block_count ||
        distorted.variances.size() != dimensions.block_count)
        return Result<Q>::failure(
            {ErrorCode::invalid_argument, "Invalid Speed Chroma channel scoring inputs"});
    const auto convert = [](const ChannelStatistics &source) {
        compatible::Parameters output;
        output.singular = source.singular;
        const auto append = [](const auto &values, const auto &cached, auto &result) {
            for (std::size_t i = 0; i < values.size(); ++i) {
                const auto exact = cached.size() == values.size() ? B32::from_bits(cached[i])
                                                                  : B32::from_q32(values[i].raw());
                result.push_back(
                    exact.to_q32() == values[i].raw() ? exact : B32::from_q32(values[i].raw()));
            }
        };
        append(source.variances, source.variance_bits, output.variances);
        append(source.entropies, source.entropy_bits, output.entropies);
        return output;
    };
    compatible::ScoreDiagnostics trace;
    const auto result =
        compatible::score(convert(reference), convert(distorted), B32::from_q32(sigma_nn.raw()),
                          B32::from_q32(nn_floor.raw()), diagnostics ? &trace : nullptr);
    if (diagnostics) {
        diagnostics->base_entropy = Q::from_raw(trace.base_entropy.to_q32());
        diagnostics->blocks.clear();
        for (const auto &block : trace.blocks)
            diagnostics->blocks.push_back(
                {Q::from_raw(block.reference.to_q32()), Q::from_raw(block.distorted.to_q32()),
                 Q::from_raw(block.difference.to_q32()), block.suppressed});
    }
    return Result<Q>::success(Q::from_raw(result.to_q32()));
}
} // namespace crossvmaf::metrics::speed_chroma::reference
