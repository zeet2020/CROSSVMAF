add_library(crossvmaf_adm3_reference STATIC
    reference.cpp
    wavelet.cpp
)
crossvmaf_use_project_headers(crossvmaf_adm3_reference)
crossvmaf_configure_target(crossvmaf_adm3_reference)
target_link_libraries(crossvmaf_adm3_reference PUBLIC crossvmaf_numeric crossvmaf_frame)

add_library(crossvmaf_adm3_vulkan STATIC
    vulkan.cpp
)
crossvmaf_use_project_headers(crossvmaf_adm3_vulkan)
crossvmaf_configure_target(crossvmaf_adm3_vulkan)
target_link_libraries(crossvmaf_adm3_vulkan PUBLIC crossvmaf_gpu crossvmaf_numeric crossvmaf_frame volk::volk)
target_compile_definitions(crossvmaf_adm3_vulkan PRIVATE VK_NO_PROTOTYPES)

crossvmaf_compile_shader(crossvmaf_adm3_vulkan src/metrics/adm3/shaders/wavelet.comp adm3_dwt_spv
    OUTPUT_NAME adm3_dwt)
crossvmaf_compile_shader(crossvmaf_adm3_vulkan src/metrics/adm3/shaders/wavelet.comp adm3_dwt_narrow_spv
    OUTPUT_NAME adm3_dwt_narrow DEFINES CROSSVMAF_ADM3_DWT_NARROW=1)
foreach(scale IN ITEMS 0 1)
    crossvmaf_compile_shader(crossvmaf_adm3_vulkan src/metrics/adm3/shaders/wavelet.comp adm3_dwt_scale${scale}_spv
        OUTPUT_NAME adm3_dwt_scale${scale} DEFINES CROSSVMAF_ADM3_DWT_NARROW=1 CROSSVMAF_ADM3_DWT_SCALE=${scale})
endforeach()
crossvmaf_compile_shader(crossvmaf_adm3_vulkan src/metrics/adm3/shaders/decouple.comp adm3_decouple_lut_spv
    OUTPUT_NAME adm3_decouple_lut DEFINES CROSSVMAF_ADM3_DECOUPLE_LUT=1 EXPECTED_UDIV_COUNT 0)
crossvmaf_compile_shader(
    crossvmaf_adm3_vulkan
    src/metrics/adm3/shaders/decouple.comp
    adm3_decouple_spv
    EXPECTED_UDIV_COUNT 1
    OUTPUT_NAME adm3_decouple)
crossvmaf_compile_shader(
    crossvmaf_adm3_vulkan
    src/metrics/adm3/shaders/segments.comp
    adm3_metric_segments_score_spv
    OUTPUT_NAME adm3_metric_segments_score
    DEFINES CROSSVMAF_ADM3_SCORE_ONLY=1
    EXPECTED_LOCAL_SIZE_X 32)
crossvmaf_compile_shader(
    crossvmaf_adm3_vulkan
    src/metrics/adm3/shaders/segments.comp
    adm3_metric_segments_detailed_spv
    OUTPUT_NAME adm3_metric_segments_detailed
    EXPECTED_LOCAL_SIZE_X 32)
crossvmaf_compile_shader(
    crossvmaf_adm3_vulkan
    src/metrics/adm3/shaders/merge_rows.comp
    adm3_merge_rows_spv
    EXPECTED_LOCAL_SIZE_X 32
    OUTPUT_NAME adm3_merge_rows)
crossvmaf_compile_shader(
    crossvmaf_adm3_vulkan
    src/metrics/adm3/shaders/merge_rows.comp
    adm3_merge_rows_stream_spv
    OUTPUT_NAME adm3_merge_rows_stream
    DEFINES CROSSVMAF_ADM3_STREAMING_PREFIX=1
    EXPECTED_LOCAL_SIZE_X 32)
crossvmaf_compile_shader(crossvmaf_adm3_vulkan src/metrics/adm3/shaders/reduce.comp adm3_reduce_spv
    OUTPUT_NAME adm3_reduce)
crossvmaf_compile_shader(
    crossvmaf_adm3_vulkan
    src/metrics/adm3/shaders/reduce.comp
    adm3_reduce_wave_spv
    OUTPUT_NAME adm3_reduce_wave
    DEFINES CROSSVMAF_ADM3_STREAMING_WAVE=1
    EXPECTED_LOCAL_SIZE_X 256)
crossvmaf_compile_shader(
    crossvmaf_adm3_vulkan
    src/metrics/adm3/shaders/pack_scale.comp
    adm3_pack_scale_score_spv
    OUTPUT_NAME adm3_pack_scale_score
    DEFINES CROSSVMAF_ADM3_SCORE_ONLY=1
    EXPECTED_LOCAL_SIZE_X 16)
crossvmaf_compile_shader(
    crossvmaf_adm3_vulkan
    src/metrics/adm3/shaders/pack_scale.comp
    adm3_pack_scale_detailed_spv
    OUTPUT_NAME adm3_pack_scale_detailed
    EXPECTED_LOCAL_SIZE_X 16)
crossvmaf_compile_shader(
    crossvmaf_adm3_vulkan
    src/metrics/adm3/shaders/pack_scale.comp
    adm3_pack_scale_score_wave_spv
    OUTPUT_NAME adm3_pack_scale_score_wave
    DEFINES
        CROSSVMAF_ADM3_SCORE_ONLY=1
        CROSSVMAF_ADM3_STREAMING_WAVE=1
    EXPECTED_LOCAL_SIZE_X 16)
crossvmaf_compile_shader(
    crossvmaf_adm3_vulkan
    src/metrics/adm3/shaders/pack_scale.comp
    adm3_pack_scale_detailed_wave_spv
    OUTPUT_NAME adm3_pack_scale_detailed_wave
    DEFINES CROSSVMAF_ADM3_STREAMING_WAVE=1
    EXPECTED_LOCAL_SIZE_X 16)
crossvmaf_compile_shader(
    crossvmaf_adm3_vulkan
    src/metrics/adm3/shaders/finalize.comp
    adm3_finalize_batch_spv
    EXPECTED_LOCAL_SIZE_X 16
    AUDIT_ADM3_FINALIZE_COOPERATIVE
    OUTPUT_NAME adm3_finalize_batch)
crossvmaf_compile_shader(
    crossvmaf_adm3_vulkan
    src/metrics/adm3/shaders/finalize.comp
    adm3_finalize_scales_wave_spv
    OUTPUT_NAME adm3_finalize_scales_wave
    DEFINES CROSSVMAF_ADM3_STREAMING_WAVE=1
    EXPECTED_LOCAL_SIZE_X 16
    AUDIT_ADM3_FINALIZE_COOPERATIVE)
crossvmaf_compile_shader(crossvmaf_adm3_vulkan src/metrics/adm3/shaders/combine.comp adm3_combine_spv
    OUTPUT_NAME adm3_combine)
crossvmaf_compile_shader(
    crossvmaf_adm3_vulkan
    src/metrics/adm3/shaders/combine.comp
    adm3_combine_wave_spv
    OUTPUT_NAME adm3_combine_wave
    DEFINES CROSSVMAF_ADM3_STREAMING_WAVE=1
    EXPECTED_LOCAL_SIZE_X 1)

crossvmaf_compile_shader(crossvmaf_adm3_vulkan src/metrics/adm3/shaders/finalize.comp
    adm3_finalize_noise_spv OUTPUT_NAME adm3_finalize_noise
    DEFINES CROSSVMAF_ADM3_PRECOMPUTED_NOISE=1 EXPECTED_LOCAL_SIZE_X 16 AUDIT_ADM3_FINALIZE_COOPERATIVE)
crossvmaf_compile_shader(crossvmaf_adm3_vulkan src/metrics/adm3/shaders/finalize.comp
    adm3_finalize_noise_wave_spv OUTPUT_NAME adm3_finalize_noise_wave
    DEFINES CROSSVMAF_ADM3_PRECOMPUTED_NOISE=1 CROSSVMAF_ADM3_STREAMING_WAVE=1
    EXPECTED_LOCAL_SIZE_X 16 AUDIT_ADM3_FINALIZE_COOPERATIVE)

foreach(rows IN ITEMS 2 4 8)
    foreach(mode IN ITEMS score detailed)
        set(segment_defines CROSSVMAF_ADM3_SEGMENT_ROWS=${rows})
        if(mode STREQUAL "score")
            list(APPEND segment_defines CROSSVMAF_ADM3_SCORE_ONLY=1)
        endif()
        crossvmaf_compile_shader(crossvmaf_adm3_vulkan src/metrics/adm3/shaders/segments_tiled.comp
            adm3_segments_${mode}_rows${rows}_spv OUTPUT_NAME adm3_segments_${mode}_rows${rows}
            DEFINES ${segment_defines} EXPECTED_LOCAL_SIZE_X 32)
    endforeach()
endforeach()

crossvmaf_compile_shader(crossvmaf_adm3_vulkan src/metrics/adm3/shaders/reduce_pack.comp
    adm3_reduce_pack_spv OUTPUT_NAME adm3_reduce_pack EXPECTED_LOCAL_SIZE_X 256)
crossvmaf_compile_shader(crossvmaf_adm3_vulkan src/metrics/adm3/shaders/reduce_pack.comp
    adm3_reduce_pack_wave_spv OUTPUT_NAME adm3_reduce_pack_wave EXPECTED_LOCAL_SIZE_X 256
    DEFINES CROSSVMAF_ADM3_STREAMING_WAVE=1)

foreach(variant IN ITEMS wide narrow wide_lut narrow_lut)
    set(paired_defines)
    # The two tile-index / 34 operations remain from wavelet.comp. Only the
    # third division is the dynamic ratio reciprocal replaced by the LUT.
    set(paired_udiv 3)
    if(variant MATCHES "narrow")
        list(APPEND paired_defines CROSSVMAF_ADM3_DWT_NARROW=1)
    endif()
    if(variant MATCHES "lut")
        list(APPEND paired_defines CROSSVMAF_ADM3_DECOUPLE_LUT=1)
        set(paired_udiv 2)
    endif()
    crossvmaf_compile_shader(crossvmaf_adm3_vulkan src/metrics/adm3/shaders/wavelet_paired.comp
        adm3_dwt_paired_${variant}_spv OUTPUT_NAME adm3_dwt_paired_${variant}
        DEFINES ${paired_defines} EXPECTED_UDIV_COUNT ${paired_udiv})
endforeach()

foreach(mode IN ITEMS score detailed)
    set(parallel_segment_defines CROSSVMAF_ADM3_SEGMENT_ROWS=4 CROSSVMAF_ADM3_SEGMENT_PARALLEL=1)
    if(mode STREQUAL "score")
        list(APPEND parallel_segment_defines CROSSVMAF_ADM3_SCORE_ONLY=1)
    endif()
    crossvmaf_compile_shader(crossvmaf_adm3_vulkan src/metrics/adm3/shaders/segments_tiled.comp
        adm3_segments_${mode}_parallel4_spv OUTPUT_NAME adm3_segments_${mode}_parallel4
        DEFINES ${parallel_segment_defines} EXPECTED_LOCAL_SIZE_X 128)
endforeach()
