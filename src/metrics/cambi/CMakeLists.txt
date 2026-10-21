add_library(crossvmaf_cambi_reference STATIC
    c_values.cpp
    reference.cpp
)
crossvmaf_use_project_headers(crossvmaf_cambi_reference)
crossvmaf_configure_target(crossvmaf_cambi_reference)
target_link_libraries(crossvmaf_cambi_reference PUBLIC crossvmaf_numeric crossvmaf_frame)

add_library(crossvmaf_cambi_vulkan STATIC
    vulkan.cpp
)
crossvmaf_use_project_headers(crossvmaf_cambi_vulkan)
crossvmaf_configure_target(crossvmaf_cambi_vulkan)
target_link_libraries(crossvmaf_cambi_vulkan PUBLIC crossvmaf_gpu crossvmaf_numeric crossvmaf_frame volk::volk)
target_compile_definitions(crossvmaf_cambi_vulkan PRIVATE VK_NO_PROTOTYPES)

crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/preprocess.comp cambi_preprocess_spv
    OUTPUT_NAME cambi_preprocess)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/mask.comp cambi_mask_spv
    OUTPUT_NAME cambi_mask)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/decimate.comp cambi_decimate_spv
    OUTPUT_NAME cambi_decimate)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/mode.comp cambi_mode_spv
    OUTPUT_NAME cambi_mode)
crossvmaf_compile_shader(
    crossvmaf_cambi_vulkan
    src/metrics/cambi/shaders/c_values_baseline.comp
    cambi_c_values_rows_spv
    EXPECTED_LOCAL_SIZE_X 32
    EXPECTED_UDIV_COUNT 2
    AUDIT_CAMBI_CVALUE_STAGED
    OUTPUT_NAME cambi_c_values_rows)
crossvmaf_compile_shader(
    crossvmaf_cambi_vulkan
    src/metrics/cambi/shaders/c_values_baseline.comp
    cambi_c_values_rows_u16_spv
    OUTPUT_NAME cambi_c_values_rows_u16
    DEFINES CAMBI_HISTOGRAM_UINT16=1
    EXPECTED_LOCAL_SIZE_X 32
    EXPECTED_UDIV_COUNT 2
    AUDIT_CAMBI_CVALUE_STAGED
    AUDIT_CAMBI_CVALUE_INT16)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_init_baseline.comp cambi_radix_init_spv
    OUTPUT_NAME cambi_radix_init)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_histogram_baseline.comp cambi_radix_histogram_spv
    OUTPUT_NAME cambi_radix_histogram)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_histogram_2d_baseline.comp cambi_radix_histogram_2d_spv
    OUTPUT_NAME cambi_radix_histogram_2d)
crossvmaf_compile_shader(
    crossvmaf_cambi_vulkan
    src/metrics/cambi/shaders/radix_update_baseline.comp
    cambi_radix_update_spv
    EXPECTED_LOCAL_SIZE_X 32
    OUTPUT_NAME cambi_radix_update)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/pool_reduce_baseline.comp cambi_pool_reduce_spv
    OUTPUT_NAME cambi_pool_reduce)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/pool_finalize_baseline.comp cambi_pool_finalize_spv
    OUTPUT_NAME cambi_pool_finalize)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/combine.comp cambi_combine_spv
    OUTPUT_NAME cambi_combine)

# Opt-in exact experiment variants; baseline modules remain available.
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/mode_shared.comp cambi_mode_shared_spv
    OUTPUT_NAME cambi_mode_shared)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u32_spv
    OUTPUT_NAME cambi_c_values_exp_u32
    DEFINES CAMBI_EXPERIMENT_CVALUE=1
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 2 AUDIT_CAMBI_CVALUE_STAGED)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u32_b32_spv
    OUTPUT_NAME cambi_c_values_exp_u32_b32
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=32
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 2 AUDIT_CAMBI_CVALUE_STAGED)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u32_b64_spv
    OUTPUT_NAME cambi_c_values_exp_u32_b64
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=64
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 2 AUDIT_CAMBI_CVALUE_STAGED)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u32_b128_spv
    OUTPUT_NAME cambi_c_values_exp_u32_b128
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=128
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 2 AUDIT_CAMBI_CVALUE_STAGED)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u32_b256_spv
    OUTPUT_NAME cambi_c_values_exp_u32_b256
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=256
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 2 AUDIT_CAMBI_CVALUE_STAGED)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u32_b497_spv
    OUTPUT_NAME cambi_c_values_exp_u32_b497
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=497
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 2 AUDIT_CAMBI_CVALUE_STAGED)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u32_lut_spv
    OUTPUT_NAME cambi_c_values_exp_u32_lut
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_RECIPROCAL_LUT=1
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 0 AUDIT_CAMBI_CVALUE_STAGED)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u32_lut_b32_spv
    OUTPUT_NAME cambi_c_values_exp_u32_lut_b32
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_RECIPROCAL_LUT=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=32
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 0 AUDIT_CAMBI_CVALUE_STAGED)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u32_lut_b64_spv
    OUTPUT_NAME cambi_c_values_exp_u32_lut_b64
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_RECIPROCAL_LUT=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=64
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 0 AUDIT_CAMBI_CVALUE_STAGED)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u32_lut_b128_spv
    OUTPUT_NAME cambi_c_values_exp_u32_lut_b128
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_RECIPROCAL_LUT=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=128
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 0 AUDIT_CAMBI_CVALUE_STAGED)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u32_lut_b256_spv
    OUTPUT_NAME cambi_c_values_exp_u32_lut_b256
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_RECIPROCAL_LUT=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=256
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 0 AUDIT_CAMBI_CVALUE_STAGED)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u32_lut_b497_spv
    OUTPUT_NAME cambi_c_values_exp_u32_lut_b497
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_RECIPROCAL_LUT=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=497
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 0 AUDIT_CAMBI_CVALUE_STAGED)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u16_spv
    OUTPUT_NAME cambi_c_values_exp_u16
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_HISTOGRAM_UINT16=1
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 2 AUDIT_CAMBI_CVALUE_STAGED AUDIT_CAMBI_CVALUE_INT16)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u16_b32_spv
    OUTPUT_NAME cambi_c_values_exp_u16_b32
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_HISTOGRAM_UINT16=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=32
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 2 AUDIT_CAMBI_CVALUE_STAGED AUDIT_CAMBI_CVALUE_INT16)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u16_b64_spv
    OUTPUT_NAME cambi_c_values_exp_u16_b64
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_HISTOGRAM_UINT16=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=64
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 2 AUDIT_CAMBI_CVALUE_STAGED AUDIT_CAMBI_CVALUE_INT16)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u16_b128_spv
    OUTPUT_NAME cambi_c_values_exp_u16_b128
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_HISTOGRAM_UINT16=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=128
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 2 AUDIT_CAMBI_CVALUE_STAGED AUDIT_CAMBI_CVALUE_INT16)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u16_b256_spv
    OUTPUT_NAME cambi_c_values_exp_u16_b256
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_HISTOGRAM_UINT16=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=256
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 2 AUDIT_CAMBI_CVALUE_STAGED AUDIT_CAMBI_CVALUE_INT16)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u16_b497_spv
    OUTPUT_NAME cambi_c_values_exp_u16_b497
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_HISTOGRAM_UINT16=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=497
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 2 AUDIT_CAMBI_CVALUE_STAGED AUDIT_CAMBI_CVALUE_INT16)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u16_lut_spv
    OUTPUT_NAME cambi_c_values_exp_u16_lut
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_HISTOGRAM_UINT16=1 CAMBI_RECIPROCAL_LUT=1
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 0 AUDIT_CAMBI_CVALUE_STAGED AUDIT_CAMBI_CVALUE_INT16)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u16_lut_b32_spv
    OUTPUT_NAME cambi_c_values_exp_u16_lut_b32
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_HISTOGRAM_UINT16=1 CAMBI_RECIPROCAL_LUT=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=32
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 0 AUDIT_CAMBI_CVALUE_STAGED AUDIT_CAMBI_CVALUE_INT16)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u16_lut_b64_spv
    OUTPUT_NAME cambi_c_values_exp_u16_lut_b64
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_HISTOGRAM_UINT16=1 CAMBI_RECIPROCAL_LUT=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=64
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 0 AUDIT_CAMBI_CVALUE_STAGED AUDIT_CAMBI_CVALUE_INT16)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u16_lut_b128_spv
    OUTPUT_NAME cambi_c_values_exp_u16_lut_b128
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_HISTOGRAM_UINT16=1 CAMBI_RECIPROCAL_LUT=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=128
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 0 AUDIT_CAMBI_CVALUE_STAGED AUDIT_CAMBI_CVALUE_INT16)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u16_lut_b256_spv
    OUTPUT_NAME cambi_c_values_exp_u16_lut_b256
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_HISTOGRAM_UINT16=1 CAMBI_RECIPROCAL_LUT=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=256
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 0 AUDIT_CAMBI_CVALUE_STAGED AUDIT_CAMBI_CVALUE_INT16)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u16_lut_b497_spv
    OUTPUT_NAME cambi_c_values_exp_u16_lut_b497
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_HISTOGRAM_UINT16=1 CAMBI_RECIPROCAL_LUT=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=497
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 0 AUDIT_CAMBI_CVALUE_STAGED AUDIT_CAMBI_CVALUE_INT16)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_histogram.comp cambi_radix_histogram_direct_spv
    OUTPUT_NAME cambi_radix_histogram_direct
    DEFINES CAMBI_SPARSE_DIRECT=1)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_histogram_2d.comp cambi_radix_histogram_2d_direct_spv
    OUTPUT_NAME cambi_radix_histogram_2d_direct
    DEFINES CAMBI_SPARSE_DIRECT=1)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_histogram_2d.comp cambi_radix_histogram_indirect_spv
    OUTPUT_NAME cambi_radix_histogram_indirect
    DEFINES CAMBI_SPARSE_DIRECT=1 CAMBI_SPARSE_INDIRECT=1)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_init.comp cambi_radix_init_three_spv
    OUTPUT_NAME cambi_radix_init_three
    DEFINES CAMBI_RADIX_THREE=1)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_update.comp cambi_radix_update_three_spv
    OUTPUT_NAME cambi_radix_update_three
    DEFINES CAMBI_RADIX_THREE=1
    EXPECTED_LOCAL_SIZE_X 32)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_histogram.comp cambi_radix_histogram_three_spv
    OUTPUT_NAME cambi_radix_histogram_three
    DEFINES CAMBI_RADIX_THREE=1)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_histogram_2d.comp cambi_radix_histogram_2d_three_spv
    OUTPUT_NAME cambi_radix_histogram_2d_three
    DEFINES CAMBI_RADIX_THREE=1)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_histogram.comp cambi_radix_histogram_three_direct_spv
    OUTPUT_NAME cambi_radix_histogram_three_direct
    DEFINES CAMBI_RADIX_THREE=1 CAMBI_SPARSE_DIRECT=1)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_histogram_2d.comp cambi_radix_histogram_2d_three_direct_spv
    OUTPUT_NAME cambi_radix_histogram_2d_three_direct
    DEFINES CAMBI_RADIX_THREE=1 CAMBI_SPARSE_DIRECT=1)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_histogram_2d.comp cambi_radix_histogram_three_indirect_spv
    OUTPUT_NAME cambi_radix_histogram_three_indirect
    DEFINES CAMBI_RADIX_THREE=1 CAMBI_SPARSE_DIRECT=1 CAMBI_SPARSE_INDIRECT=1)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/pool_reduce.comp cambi_pool_reduce_direct_spv
    OUTPUT_NAME cambi_pool_reduce_direct
    DEFINES CAMBI_SPARSE_DIRECT=1)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/pool_finalize.comp cambi_pool_finalize_direct_spv
    OUTPUT_NAME cambi_pool_finalize_direct
    DEFINES CAMBI_SPARSE_DIRECT=1)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/sparse_prepare.comp cambi_sparse_prepare_spv
    OUTPUT_NAME cambi_sparse_prepare)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_init.comp cambi_radix_init_three9_spv
    OUTPUT_NAME cambi_radix_init_three9
    DEFINES CAMBI_RADIX_THREE=1 CAMBI_RADIX_MAX_BITS=9)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_update.comp cambi_radix_update_three9_spv
    OUTPUT_NAME cambi_radix_update_three9
    DEFINES CAMBI_RADIX_THREE=1 CAMBI_RADIX_MAX_BITS=9
    EXPECTED_LOCAL_SIZE_X 32)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_histogram.comp cambi_radix_histogram_three9_spv
    OUTPUT_NAME cambi_radix_histogram_three9
    DEFINES CAMBI_RADIX_THREE=1 CAMBI_RADIX_MAX_BITS=9)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_histogram_2d.comp cambi_radix_histogram_2d_three9_spv
    OUTPUT_NAME cambi_radix_histogram_2d_three9
    DEFINES CAMBI_RADIX_THREE=1 CAMBI_RADIX_MAX_BITS=9)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_histogram.comp cambi_radix_histogram_three9_direct_spv
    OUTPUT_NAME cambi_radix_histogram_three9_direct
    DEFINES CAMBI_RADIX_THREE=1 CAMBI_RADIX_MAX_BITS=9 CAMBI_SPARSE_DIRECT=1)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_histogram_2d.comp cambi_radix_histogram_2d_three9_direct_spv
    OUTPUT_NAME cambi_radix_histogram_2d_three9_direct
    DEFINES CAMBI_RADIX_THREE=1 CAMBI_RADIX_MAX_BITS=9 CAMBI_SPARSE_DIRECT=1)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_histogram_2d.comp cambi_radix_histogram_three9_indirect_spv
    OUTPUT_NAME cambi_radix_histogram_three9_indirect
    DEFINES CAMBI_RADIX_THREE=1 CAMBI_RADIX_MAX_BITS=9 CAMBI_SPARSE_DIRECT=1 CAMBI_SPARSE_INDIRECT=1)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_init.comp cambi_radix_init_three10_spv
    OUTPUT_NAME cambi_radix_init_three10
    DEFINES CAMBI_RADIX_THREE=1 CAMBI_RADIX_MAX_BITS=10)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_update.comp cambi_radix_update_three10_spv
    OUTPUT_NAME cambi_radix_update_three10
    DEFINES CAMBI_RADIX_THREE=1 CAMBI_RADIX_MAX_BITS=10
    EXPECTED_LOCAL_SIZE_X 32)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_histogram.comp cambi_radix_histogram_three10_spv
    OUTPUT_NAME cambi_radix_histogram_three10
    DEFINES CAMBI_RADIX_THREE=1 CAMBI_RADIX_MAX_BITS=10)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_histogram_2d.comp cambi_radix_histogram_2d_three10_spv
    OUTPUT_NAME cambi_radix_histogram_2d_three10
    DEFINES CAMBI_RADIX_THREE=1 CAMBI_RADIX_MAX_BITS=10)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_histogram.comp cambi_radix_histogram_three10_direct_spv
    OUTPUT_NAME cambi_radix_histogram_three10_direct
    DEFINES CAMBI_RADIX_THREE=1 CAMBI_RADIX_MAX_BITS=10 CAMBI_SPARSE_DIRECT=1)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_histogram_2d.comp cambi_radix_histogram_2d_three10_direct_spv
    OUTPUT_NAME cambi_radix_histogram_2d_three10_direct
    DEFINES CAMBI_RADIX_THREE=1 CAMBI_RADIX_MAX_BITS=10 CAMBI_SPARSE_DIRECT=1)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/radix_histogram_2d.comp cambi_radix_histogram_three10_indirect_spv
    OUTPUT_NAME cambi_radix_histogram_three10_indirect
    DEFINES CAMBI_RADIX_THREE=1 CAMBI_RADIX_MAX_BITS=10 CAMBI_SPARSE_DIRECT=1 CAMBI_SPARSE_INDIRECT=1)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u32_b32_indirect_spv
    OUTPUT_NAME cambi_c_values_exp_u32_b32_indirect
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=32 CAMBI_BUCKET_INDIRECT=1
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 2 AUDIT_CAMBI_CVALUE_STAGED)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u32_b64_indirect_spv
    OUTPUT_NAME cambi_c_values_exp_u32_b64_indirect
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=64 CAMBI_BUCKET_INDIRECT=1
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 2 AUDIT_CAMBI_CVALUE_STAGED)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u32_b128_indirect_spv
    OUTPUT_NAME cambi_c_values_exp_u32_b128_indirect
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=128 CAMBI_BUCKET_INDIRECT=1
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 2 AUDIT_CAMBI_CVALUE_STAGED)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u32_b256_indirect_spv
    OUTPUT_NAME cambi_c_values_exp_u32_b256_indirect
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=256 CAMBI_BUCKET_INDIRECT=1
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 2 AUDIT_CAMBI_CVALUE_STAGED)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u32_b497_indirect_spv
    OUTPUT_NAME cambi_c_values_exp_u32_b497_indirect
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=497 CAMBI_BUCKET_INDIRECT=1
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 2 AUDIT_CAMBI_CVALUE_STAGED)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u32_lut_b32_indirect_spv
    OUTPUT_NAME cambi_c_values_exp_u32_lut_b32_indirect
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=32 CAMBI_BUCKET_INDIRECT=1 CAMBI_RECIPROCAL_LUT=1
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 0 AUDIT_CAMBI_CVALUE_STAGED)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u32_lut_b64_indirect_spv
    OUTPUT_NAME cambi_c_values_exp_u32_lut_b64_indirect
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=64 CAMBI_BUCKET_INDIRECT=1 CAMBI_RECIPROCAL_LUT=1
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 0 AUDIT_CAMBI_CVALUE_STAGED)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u32_lut_b128_indirect_spv
    OUTPUT_NAME cambi_c_values_exp_u32_lut_b128_indirect
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=128 CAMBI_BUCKET_INDIRECT=1 CAMBI_RECIPROCAL_LUT=1
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 0 AUDIT_CAMBI_CVALUE_STAGED)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u32_lut_b256_indirect_spv
    OUTPUT_NAME cambi_c_values_exp_u32_lut_b256_indirect
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=256 CAMBI_BUCKET_INDIRECT=1 CAMBI_RECIPROCAL_LUT=1
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 0 AUDIT_CAMBI_CVALUE_STAGED)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u32_lut_b497_indirect_spv
    OUTPUT_NAME cambi_c_values_exp_u32_lut_b497_indirect
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=497 CAMBI_BUCKET_INDIRECT=1 CAMBI_RECIPROCAL_LUT=1
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 0 AUDIT_CAMBI_CVALUE_STAGED)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u16_b32_indirect_spv
    OUTPUT_NAME cambi_c_values_exp_u16_b32_indirect
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=32 CAMBI_BUCKET_INDIRECT=1 CAMBI_HISTOGRAM_UINT16=1
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 2 AUDIT_CAMBI_CVALUE_STAGED AUDIT_CAMBI_CVALUE_INT16)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u16_b64_indirect_spv
    OUTPUT_NAME cambi_c_values_exp_u16_b64_indirect
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=64 CAMBI_BUCKET_INDIRECT=1 CAMBI_HISTOGRAM_UINT16=1
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 2 AUDIT_CAMBI_CVALUE_STAGED AUDIT_CAMBI_CVALUE_INT16)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u16_b128_indirect_spv
    OUTPUT_NAME cambi_c_values_exp_u16_b128_indirect
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=128 CAMBI_BUCKET_INDIRECT=1 CAMBI_HISTOGRAM_UINT16=1
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 2 AUDIT_CAMBI_CVALUE_STAGED AUDIT_CAMBI_CVALUE_INT16)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u16_b256_indirect_spv
    OUTPUT_NAME cambi_c_values_exp_u16_b256_indirect
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=256 CAMBI_BUCKET_INDIRECT=1 CAMBI_HISTOGRAM_UINT16=1
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 2 AUDIT_CAMBI_CVALUE_STAGED AUDIT_CAMBI_CVALUE_INT16)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u16_b497_indirect_spv
    OUTPUT_NAME cambi_c_values_exp_u16_b497_indirect
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=497 CAMBI_BUCKET_INDIRECT=1 CAMBI_HISTOGRAM_UINT16=1
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 2 AUDIT_CAMBI_CVALUE_STAGED AUDIT_CAMBI_CVALUE_INT16)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u16_lut_b32_indirect_spv
    OUTPUT_NAME cambi_c_values_exp_u16_lut_b32_indirect
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=32 CAMBI_BUCKET_INDIRECT=1 CAMBI_HISTOGRAM_UINT16=1 CAMBI_RECIPROCAL_LUT=1
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 0 AUDIT_CAMBI_CVALUE_STAGED AUDIT_CAMBI_CVALUE_INT16)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u16_lut_b64_indirect_spv
    OUTPUT_NAME cambi_c_values_exp_u16_lut_b64_indirect
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=64 CAMBI_BUCKET_INDIRECT=1 CAMBI_HISTOGRAM_UINT16=1 CAMBI_RECIPROCAL_LUT=1
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 0 AUDIT_CAMBI_CVALUE_STAGED AUDIT_CAMBI_CVALUE_INT16)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u16_lut_b128_indirect_spv
    OUTPUT_NAME cambi_c_values_exp_u16_lut_b128_indirect
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=128 CAMBI_BUCKET_INDIRECT=1 CAMBI_HISTOGRAM_UINT16=1 CAMBI_RECIPROCAL_LUT=1
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 0 AUDIT_CAMBI_CVALUE_STAGED AUDIT_CAMBI_CVALUE_INT16)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u16_lut_b256_indirect_spv
    OUTPUT_NAME cambi_c_values_exp_u16_lut_b256_indirect
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=256 CAMBI_BUCKET_INDIRECT=1 CAMBI_HISTOGRAM_UINT16=1 CAMBI_RECIPROCAL_LUT=1
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 0 AUDIT_CAMBI_CVALUE_STAGED AUDIT_CAMBI_CVALUE_INT16)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/c_values.comp cambi_c_values_exp_u16_lut_b497_indirect_spv
    OUTPUT_NAME cambi_c_values_exp_u16_lut_b497_indirect
    DEFINES CAMBI_EXPERIMENT_CVALUE=1 CAMBI_SMALL_BUCKETS=1 CAMBI_BUCKETS=497 CAMBI_BUCKET_INDIRECT=1 CAMBI_HISTOGRAM_UINT16=1 CAMBI_RECIPROCAL_LUT=1
    EXPECTED_LOCAL_SIZE_X 32 EXPECTED_UDIV_COUNT 0 AUDIT_CAMBI_CVALUE_STAGED AUDIT_CAMBI_CVALUE_INT16)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/bucket_classify.comp cambi_bucket_classify_spv
    OUTPUT_NAME cambi_bucket_classify)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/bucket_dispatch.comp cambi_bucket_dispatch_spv
    OUTPUT_NAME cambi_bucket_dispatch)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/mode_horizontal.comp cambi_mode_horizontal_spv
    OUTPUT_NAME cambi_mode_horizontal)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/mode_rows.comp cambi_mode_rows2_spv
    OUTPUT_NAME cambi_mode_rows2
    DEFINES CAMBI_MODE_ROWS=2 EXPECTED_LOCAL_SIZE_X 128)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/mode_rows.comp cambi_mode_rows4_spv
    OUTPUT_NAME cambi_mode_rows4
    DEFINES CAMBI_MODE_ROWS=4 EXPECTED_LOCAL_SIZE_X 64)
crossvmaf_compile_shader(crossvmaf_cambi_vulkan src/metrics/cambi/shaders/bucket_classify.comp cambi_bucket_classify_certificate_spv
    OUTPUT_NAME cambi_bucket_classify_certificate
    DEFINES CAMBI_HALO_CERTIFICATE=1
    EXPECTED_LOCAL_SIZE_X 32)
