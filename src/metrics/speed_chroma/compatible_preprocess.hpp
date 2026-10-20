#pragma once
#include "crossvmaf/frame.hpp"
#include "metrics/speed_chroma/compatible_axis.hpp"
#include "metrics/speed_chroma/compatible_statistics.hpp"

namespace crossvmaf::metrics::speed_chroma::compatible {
Result<std::vector<integer_binary::Binary32>> preprocess(const PlaneView &plane,
                                                         const Dimensions &dimensions,
                                                         const Config &config,
                                                         std::uint8_t bit_depth);
} // namespace crossvmaf::metrics::speed_chroma::compatible
