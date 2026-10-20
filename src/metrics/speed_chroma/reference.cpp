#include "metrics/speed_chroma/reference.hpp"
#include "metrics/speed_chroma/compatible_preprocess.hpp"
#include "video/frame.hpp"
#include <stdexcept>

namespace crossvmaf::metrics::speed_chroma::reference {
using Q = numeric::Q32_32;
using B32 = integer_binary::Binary32;

Result<std::vector<std::int64_t>> detail::preprocess_channel(const PlaneView &plane,
                                                             const Dimensions &dimensions,
                                                             const Config &config,
                                                             std::uint8_t bit_depth) {
    const auto values = compatible::preprocess(plane, dimensions, config, bit_depth);
    if (!values)
        return Result<std::vector<std::int64_t>>::failure(values.error());
    std::vector<std::int64_t> output;
    output.reserve(values.value().size());
    for (const auto value : values.value())
        output.push_back(value.to_q32());
    return Result<std::vector<std::int64_t>>::success(std::move(output));
}

Reference::Reference(FrameDescriptor descriptor, Config config)
    : descriptor_(descriptor), config_(config) {
    const auto dimensions = make_dimensions(plane_width(descriptor_, 1U),
                                            plane_height(descriptor_, 1U), config_.prescale);
    if (!dimensions)
        throw std::length_error("Speed Chroma workspace dimensions are invalid");
    dimensions_ = dimensions.value();
}

Result<Q32Value> Reference::compute(const FrameView &reference,
                                    const FrameView &distorted) noexcept {
    auto result = compute_detailed(reference, distorted);
    if (!result)
        return Result<Q32Value>::failure(result.error());
    return Result<Q32Value>::success(result.value().uv);
}

Result<DetailedResult> Reference::compute_detailed(const FrameView &reference,
                                                   const FrameView &distorted) noexcept {
    const auto descriptor = video::validate_frame_layout(descriptor_);
    if (!descriptor)
        return Result<DetailedResult>::failure(descriptor.error());
    const auto rv = video::validate_plane_views(descriptor_, reference);
    const auto dv = video::validate_plane_views(descriptor_, distorted);
    if (!rv || !dv)
        return Result<DetailedResult>::failure(!rv ? rv.error() : dv.error());
    if (reference.index != distorted.index)
        return Result<DetailedResult>::failure(
            {ErrorCode::invalid_argument,
             "Speed Chroma reference and distorted frame indices must match"});
    if (config_.kernel_scale != Q::from_integer(1) || config_.sigma_nn.raw() <= 0 ||
        config_.nn_floor.raw() < 0 || config_.weight_variance_mode != 5 ||
        config_.maximum.raw() < 0 ||
        (config_.prescale_method != PrescaleMethod::nearest &&
         config_.prescale_method != PrescaleMethod::bilinear))
        return Result<DetailedResult>::failure(
            {ErrorCode::unsupported_model, "Unsupported pinned Speed Chroma parameters"});
    try {
        std::array<B32, 2> scores{};
        std::array<bool, 2> singular{};
        const B32 sigma = B32::from_q32(config_.sigma_nn.raw());
        const B32 floor = B32::from_q32(config_.nn_floor.raw());
        for (std::size_t channel = 0; channel < 2; ++channel) {
            const auto r = compatible::preprocess(reference.planes[channel + 1], dimensions_,
                                                  config_, descriptor_.bit_depth);
            const auto d = compatible::preprocess(distorted.planes[channel + 1], dimensions_,
                                                  config_, descriptor_.bit_depth);
            if (!r || !d)
                return Result<DetailedResult>::failure(!r ? r.error() : d.error());
            const auto rp = compatible::estimate(dimensions_, r.value(), sigma);
            const auto dp = compatible::estimate(dimensions_, d.value(), sigma);
            scores[channel] = compatible::score(rp, dp, sigma, floor);
            singular[channel] = rp.singular || dp.singular;
        }
        const auto combined = singular[0] && !singular[1]   ? scores[1]
                              : singular[1] && !singular[0] ? scores[0]
                                                            : (scores[0] + scores[1]) / B32(2);
        const B32 maximum = B32::from_q32(config_.maximum.raw());
        const auto clipped = [maximum](B32 value) {
            return Q32Value{(value < maximum ? value : maximum).to_q32()};
        };
        return Result<DetailedResult>::success(
            {clipped(scores[0]), clipped(scores[1]), clipped(combined), singular[0], singular[1],
             dimensions_, (combined < maximum ? combined : maximum).bits});
    } catch (const std::exception &error) {
        return Result<DetailedResult>::failure({ErrorCode::invalid_state, error.what()});
    }
}
} // namespace crossvmaf::metrics::speed_chroma::reference
