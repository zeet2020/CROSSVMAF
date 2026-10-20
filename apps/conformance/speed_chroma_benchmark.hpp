#pragma once
#include <filesystem>
#include <string_view>

namespace crossvmaf::conformance {
[[nodiscard]] int run_speed_chroma_benchmark(std::string_view backend,
                                             const std::filesystem::path &output_directory);
[[nodiscard]] int run_speed_chroma_batch(std::string_view backend,
                                         const std::filesystem::path &manifest,
                                         const std::filesystem::path &output);
} // namespace crossvmaf::conformance
