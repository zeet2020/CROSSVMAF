#include "speed_chroma_benchmark.hpp"
#include "frame_uploader.hpp"
#include "metrics/speed_chroma/reference.hpp"
#include "metrics/speed_chroma/vulkan.hpp"
#include "scoring/model.hpp"
#include "synthetic_frame.hpp"
#include <chrono>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <sstream>

namespace crossvmaf::conformance {
int run_speed_chroma_batch(std::string_view backend, const std::filesystem::path &manifest,
                           const std::filesystem::path &output_path) {
    if (backend != "cpu" && backend != "gpu")
        return 2;
    std::ifstream input(manifest);
    std::ofstream output(output_path);
    if (!input || !output)
        return 3;
    std::unique_ptr<gpu::Device> device;
    if (backend == "gpu") {
        auto created = gpu::Device::create({});
        if (!created) {
            std::cerr << created.error().message << '\n';
            return 4;
        }
        device = std::move(created).value();
    }
    output << "name,model,u_raw,v_raw,uv_raw,u_singular,v_singular,milliseconds\n"
           << std::setprecision(17);
    std::string line;
    while (std::getline(input, line)) {
        if (line.empty() || line.front() == '#')
            continue;
        std::array<std::string, 8> fields;
        std::istringstream row(line);
        for (auto &field : fields)
            if (!std::getline(row, field, '\t'))
                return 5;
        try {
            const auto width = static_cast<std::uint32_t>(std::stoul(fields[1]));
            const auto height = static_cast<std::uint32_t>(std::stoul(fields[2]));
            const auto depth = static_cast<std::uint8_t>(std::stoul(fields[3]));
            const auto format = fields[4] == "420"   ? PixelFormat::yuv420p
                                : fields[4] == "422" ? PixelFormat::yuv422p
                                                     : PixelFormat::yuv444p;
            const FrameDescriptor descriptor{width, height, depth, format};
            const auto valid = video::validate_frame_layout(descriptor);
            if (!valid) {
                std::cerr << valid.error().message << '\n';
                return 6;
            }
            const auto model = parse_model(fields[5]);
            if (!model)
                return 7;
            const auto *packed = scoring::find_packed_model(model.value());
            if (!packed)
                return 7;
            using Q = numeric::Q32_32;
            const metrics::speed_chroma::Config config{
                Q::from_raw(packed->speed_chroma.kernel_scale_raw),
                Q::from_raw(packed->speed_chroma.prescale_raw),
                packed->speed_chroma.prescale_method == scoring::ScalingMethod::bilinear
                    ? metrics::speed_chroma::PrescaleMethod::bilinear
                    : metrics::speed_chroma::PrescaleMethod::nearest,
                Q::from_raw(packed->speed_chroma.sigma_nn_raw),
                Q::from_raw(packed->speed_chroma.nn_floor_raw),
                packed->speed_chroma.weight_variance_mode,
                Q::from_raw(packed->speed_chroma.maximum_raw)};
            std::array<OwnedFrame, 2> frames;
            for (std::size_t side = 0; side < 2; ++side) {
                std::ifstream source(fields[6 + side], std::ios::binary);
                for (std::size_t plane = 0; plane < 3; ++plane) {
                    frames[side].strides[plane] =
                        std::size_t{plane_width(descriptor, plane)} * (depth == 8 ? 1U : 2U);
                    frames[side].planes[plane].resize(frames[side].strides[plane] *
                                                      plane_height(descriptor, plane));
                    auto &bytes = frames[side].planes[plane];
                    source.read(reinterpret_cast<char *>(bytes.data()),
                                static_cast<std::streamsize>(bytes.size()));
                }
                if (!source) {
                    std::cerr << "Cannot read raw frame " << fields[6 + side] << '\n';
                    return 8;
                }
            }
            const auto write_result = [&](const auto &result,
                                          std::chrono::steady_clock::time_point start) {
                if (!result) {
                    std::cerr << fields[0] << ": " << result.error().message << '\n';
                    return false;
                }
                const auto elapsed = std::chrono::duration<double, std::milli>(
                                         std::chrono::steady_clock::now() - start)
                                         .count();
                const auto &value = result.value();
                output << fields[0] << ',' << fields[5] << ',' << value.u.raw_q32_32 << ','
                       << value.v.raw_q32_32 << ',' << value.uv.raw_q32_32 << ','
                       << value.u_singular << ',' << value.v_singular << ',' << elapsed << '\n';
                output.flush();
                return true;
            };
            if (backend == "cpu") {
                metrics::speed_chroma::reference::Reference executor(descriptor, config);
                const auto start = std::chrono::steady_clock::now();
                if (!write_result(executor.compute_detailed(frames[0].view(), frames[1].view()),
                                  start))
                    return 9;
            } else {
                auto uploader = FrameUploader::create(device->device_view(), descriptor);
                auto executor = metrics::speed_chroma::vulkan::Executor::create(
                    device->device_view(), descriptor, config);
                if (!uploader || !executor)
                    return 10;
                const auto pair = uploader.value()->upload(frames[0].view(), frames[1].view());
                if (!pair)
                    return 11;
                const auto start = std::chrono::steady_clock::now();
                if (!write_result(executor.value()->compute_detailed(pair.value().reference,
                                                                     pair.value().distorted),
                                  start))
                    return 12;
            }
        } catch (const std::exception &error) {
            std::cerr << error.what() << '\n';
            return 13;
        }
    }
    return output ? 0 : 14;
}

int run_speed_chroma_benchmark(std::string_view backend,
                               const std::filesystem::path &output_directory) {
    const bool profile = backend == "gpu-profile";
    if (profile) backend = "gpu";
    if (backend != "cpu" && backend != "gpu")
        return 2;
    std::filesystem::create_directories(output_directory);
    std::ofstream output(output_directory / (std::string(backend) + ".csv"));
    if (!output)
        return 3;
    output << std::setprecision(17)
           << "width,height,bit_depth,iteration,milliseconds,u_raw,v_raw,uv_raw,u_singular,v_"
              "singular\n";
    const auto *packed = scoring::find_packed_model(ModelVariant::v1_0_16_3d0h);
    if (packed == nullptr)
        return 4;
    using Q = numeric::Q32_32;
    const metrics::speed_chroma::Config config{Q::from_raw(packed->speed_chroma.kernel_scale_raw),
                                               Q::from_raw(packed->speed_chroma.prescale_raw),
                                               metrics::speed_chroma::PrescaleMethod::nearest,
                                               Q::from_raw(packed->speed_chroma.sigma_nn_raw),
                                               Q::from_raw(packed->speed_chroma.nn_floor_raw),
                                               packed->speed_chroma.weight_variance_mode,
                                               Q::from_raw(packed->speed_chroma.maximum_raw)};
    const std::array<FrameDescriptor, 3> cases{{
        {216U, 216U, 10U, PixelFormat::yuv444p},
        {640U, 360U, 8U, PixelFormat::yuv420p},
        {1920U, 1080U, 10U, PixelFormat::yuv420p},
    }};
    for (const auto descriptor : cases) {
        const auto reference = make_speed_chroma_frame(descriptor, false);
        const auto distorted = make_speed_chroma_frame(descriptor, true);
        const std::string stem = std::to_string(descriptor.width) + "x" +
                                 std::to_string(descriptor.height) + "-" +
                                 std::to_string(descriptor.bit_depth);
        if (!reference.write_raw(output_directory / (stem + "-ref.yuv"), descriptor) ||
            !distorted.write_raw(output_directory / (stem + "-dist.yuv"), descriptor))
            return 5;
        auto measure = [&](auto &&compute) {
            const int warmup = backend == "cpu" ? 1 : 5;
            const int repeats = backend == "cpu" ? 5 : 40;
            for (int i = -warmup; i < repeats; ++i) {
                const auto start = std::chrono::steady_clock::now();
                const auto result = compute();
                const auto end = std::chrono::steady_clock::now();
                if (!result) {
                    std::cerr << result.error().message << '\n';
                    return false;
                }
                if (i < 0)
                    continue;
                const auto &value = result.value();
                output << descriptor.width << ',' << descriptor.height << ','
                       << static_cast<unsigned>(descriptor.bit_depth) << ',' << i << ','
                       << std::chrono::duration<double, std::milli>(end - start).count() << ','
                       << value.u.raw_q32_32 << ',' << value.v.raw_q32_32 << ','
                       << value.uv.raw_q32_32 << ',' << value.u_singular << ',' << value.v_singular
                       << '\n';
            }
            return true;
        };
        if (backend == "cpu") {
            metrics::speed_chroma::reference::Reference executor(descriptor, config);
            if (!measure(
                    [&] { return executor.compute_detailed(reference.view(), distorted.view()); }))
                return 6;
        } else {
            auto context = gpu::Device::create({});
            if (!context) {
                std::cerr << context.error().message << '\n';
                return 7;
            }
            std::cout << "device=" << context.value()->device_info().name << '\n';
            gpu::TelemetryCollector collector(profile);
            metrics::speed_chroma::vulkan::Telemetry telemetry(collector);
            auto uploader = FrameUploader::create(context.value()->device_view(), descriptor);
            auto executor = metrics::speed_chroma::vulkan::Executor::create(
                context.value()->device_view(), descriptor, config, &telemetry);
            if (!uploader || !executor)
                return 8;
            const auto pair = uploader.value()->upload(reference.view(), distorted.view());
            if (!pair)
                return 9;
            if (!measure([&] {
                    return executor.value()->compute_detailed(pair.value().reference,
                                                              pair.value().distorted);
                }))
                return 10;
            if (collector.enabled()) {
                std::ofstream stages(output_directory / (stem + "-stages.csv"));
                stages << "stage,calls,mean_ms,min_ms,max_ms\n" << std::setprecision(12);
                for (std::size_t i = 0; i < metrics::speed_chroma::vulkan::gpu_stage_count; ++i) {
                    const auto stage = static_cast<metrics::speed_chroma::vulkan::GpuStage>(i);
                    const auto &statistics = telemetry.stage_statistics(stage);
                    stages << metrics::speed_chroma::vulkan::gpu_stage_name(stage) << ','
                           << statistics.call_count << ','
                           << (statistics.call_count == 0 ? 0 : statistics.total_nanoseconds /
                               statistics.call_count / 1000000) << ','
                           << statistics.minimum_nanoseconds / 1000000 << ','
                           << statistics.maximum_nanoseconds / 1000000 << '\n';
                }
            }
        }
    }
    return output ? 0 : 11;
}
} // namespace crossvmaf::conformance
