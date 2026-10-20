#pragma once
#include "metrics/speed_chroma/integer_binary.hpp"
#include "metrics/speed_chroma/speed_chroma.hpp"
#include <span>
#include <vector>

namespace crossvmaf::metrics::speed_chroma::compatible {
struct Parameters {
    std::vector<integer_binary::Binary32> means;
    std::vector<integer_binary::Binary32> covariance;
    std::vector<integer_binary::Binary32> eigenvalues;
    std::vector<integer_binary::Binary32> tridiagonal_diagonal;
    std::vector<integer_binary::Binary32> tridiagonal_subdiagonal;
    std::vector<integer_binary::Binary32> variances;
    std::vector<integer_binary::Binary32> entropies;
    bool singular{};
};

Parameters
estimate(const Dimensions &dimensions, std::span<const integer_binary::Binary32> highpass,
         integer_binary::Binary32 sigma = integer_binary::Binary32::from_bits(0x3e428f5cU));
struct ScoreBlock {
    integer_binary::Binary32 reference;
    integer_binary::Binary32 distorted;
    integer_binary::Binary32 difference;
    bool suppressed{};
};
struct ScoreDiagnostics {
    integer_binary::Binary32 base_entropy;
    std::vector<ScoreBlock> blocks;
};
integer_binary::Binary32
score(const Parameters &reference, const Parameters &distorted,
      integer_binary::Binary32 sigma = integer_binary::Binary32::from_bits(0x3e428f5cU),
      integer_binary::Binary32 floor = integer_binary::Binary32::from_bits(0x3dcccccdU),
      ScoreDiagnostics *diagnostics = nullptr);
} // namespace crossvmaf::metrics::speed_chroma::compatible
