#pragma once
#include "metrics/speed_chroma/speed_chroma.hpp"
#include "crossvmaf/frame.hpp"
#include "metrics/speed_chroma/reference_math.hpp"
#include <array>
#include <cstdint>
#include <vector>

namespace crossvmaf::metrics::speed_chroma::reference {

} // namespace crossvmaf::metrics::speed_chroma::reference

namespace crossvmaf::metrics::speed_chroma::reference {

namespace detail {

struct AxisSample {
    std::uint32_t first{};
    std::uint32_t second{};
    numeric::Q32_32 fraction{};
};

// Returns signed Q32 raw highpass samples.
[[nodiscard]] Result<std::vector<std::int64_t>> preprocess_channel(const PlaneView &plane,
                                                                   const Dimensions &dimensions,
                                                                   const Config &config,
                                                                   std::uint8_t bit_depth);

} // namespace detail

class Reference final {
  public:
    Reference(FrameDescriptor descriptor, Config config);

    [[nodiscard]] Result<Q32Value> compute(const FrameView &reference,
                                           const FrameView &distorted) noexcept;
    [[nodiscard]] Result<DetailedResult> compute_detailed(const FrameView &reference,
                                                          const FrameView &distorted) noexcept;

  private:
    FrameDescriptor descriptor_;
    Config config_;
    Dimensions dimensions_{};
};

} // namespace crossvmaf::metrics::speed_chroma::reference
