add_library(crossvmaf_speed_chroma_reference STATIC
    integer_binary.cpp
    compatible_statistics.cpp
    compatible_preprocess.cpp
    linear_algebra.cpp
    reference.cpp
    geometry.cpp
    statistics.cpp
)
crossvmaf_use_project_headers(crossvmaf_speed_chroma_reference)
crossvmaf_configure_target(crossvmaf_speed_chroma_reference)
target_link_libraries(crossvmaf_speed_chroma_reference PUBLIC crossvmaf_numeric crossvmaf_frame)

add_library(crossvmaf_speed_chroma_vulkan STATIC
    vulkan.cpp
)
crossvmaf_use_project_headers(crossvmaf_speed_chroma_vulkan)
crossvmaf_configure_target(crossvmaf_speed_chroma_vulkan)
target_link_libraries(crossvmaf_speed_chroma_vulkan PUBLIC crossvmaf_gpu crossvmaf_numeric crossvmaf_frame volk::volk)
target_compile_definitions(crossvmaf_speed_chroma_vulkan PRIVATE VK_NO_PROTOTYPES)

crossvmaf_compile_shader(crossvmaf_speed_chroma_vulkan
    src/metrics/speed_chroma/shaders/compatible_arithmetic.comp
    speed_chroma_compatible_arithmetic_spv
    OUTPUT_NAME speed_chroma_compatible_arithmetic
    EXPECTED_LOCAL_SIZE_X 64
    DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/shaders/integer_binary.glsl")

foreach(phase RANGE 1 14)
    if(phase EQUAL 1 OR phase EQUAL 3 OR phase EQUAL 7 OR phase EQUAL 12 OR phase EQUAL 13)
        set(compatible_local_size 32)
    elseif(phase EQUAL 6)
        set(compatible_local_size 256)
    else()
        set(compatible_local_size 64)
    endif()
    crossvmaf_compile_shader(crossvmaf_speed_chroma_vulkan
        src/metrics/speed_chroma/shaders/compatible_score.comp
        speed_chroma_compatible_${phase}_spv
        OUTPUT_NAME speed_chroma_compatible_${phase}
        DEFINES CROSSVMAF_SPEED_CHROMA_PIPELINE=${phase}
        EXPECTED_LOCAL_SIZE_X ${compatible_local_size}
        DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/shaders/integer_binary.glsl"
            "${CMAKE_CURRENT_SOURCE_DIR}/shaders/compatible_covariance.glsl"
            "${CMAKE_CURRENT_SOURCE_DIR}/shaders/compatible_covariance_fallback.glsl"
            "${CMAKE_CURRENT_SOURCE_DIR}/shaders/compatible_covariance_plan.glsl"
            "${CMAKE_CURRENT_SOURCE_DIR}/shaders/compatible_covariance_bounds.glsl"
            "${CMAKE_CURRENT_SOURCE_DIR}/shaders/compatible_covariance_sparse.glsl"
            "${CMAKE_CURRENT_SOURCE_DIR}/shaders/compatible_eigen.glsl")
endforeach()

foreach(qr_size IN ITEMS 64 128)
    foreach(wave IN ITEMS 0 1)
        set(qr_name speed_chroma_compatible_qr_${qr_size}_${wave})
        crossvmaf_compile_shader(crossvmaf_speed_chroma_vulkan
            src/metrics/speed_chroma/shaders/compatible_score.comp
            ${qr_name}_spv OUTPUT_NAME ${qr_name}
            DEFINES CROSSVMAF_SPEED_CHROMA_PIPELINE=6
                CROSSVMAF_SPEED_CHROMA_QR_LOCAL_SIZE=${qr_size}
                CROSSVMAF_SPEED_CHROMA_STREAMING_WAVE=${wave}
            EXPECTED_LOCAL_SIZE_X ${qr_size}
            DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/shaders/integer_binary.glsl"
                "${CMAKE_CURRENT_SOURCE_DIR}/shaders/compatible_eigen.glsl")
    endforeach()
endforeach()

foreach(stage IN ITEMS scale vertical_filter local_filter antialias)
    crossvmaf_compile_shader(crossvmaf_speed_chroma_vulkan
        src/metrics/speed_chroma/shaders/compatible_${stage}.comp
        speed_chroma_compatible_${stage}_spv
        OUTPUT_NAME speed_chroma_compatible_${stage}
        DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/shaders/integer_binary.glsl"
            "${CMAKE_CURRENT_SOURCE_DIR}/shaders/compatible_preprocess_math.glsl"
            "${CMAKE_CURRENT_SOURCE_DIR}/shaders/compatible_sampling.glsl")
endforeach()
foreach(variant IN ITEMS identity identity_products prescale_fused)
    if(variant STREQUAL "prescale_fused")
        set(compatible_aa_defines CROSSVMAF_SPEED_CHROMA_PRESCALE_FUSED=1)
    else()
        set(compatible_aa_defines CROSSVMAF_SPEED_CHROMA_IDENTITY_SCALE=1)
    endif()
    if(variant STREQUAL "identity_products")
        list(APPEND compatible_aa_defines CROSSVMAF_SPEED_CHROMA_IDENTITY_PRODUCTS=1)
    endif()
    crossvmaf_compile_shader(crossvmaf_speed_chroma_vulkan
        src/metrics/speed_chroma/shaders/compatible_antialias.comp
        speed_chroma_compatible_antialias_${variant}_spv
        OUTPUT_NAME speed_chroma_compatible_antialias_${variant}
        DEFINES ${compatible_aa_defines}
        DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/shaders/integer_binary.glsl"
            "${CMAKE_CURRENT_SOURCE_DIR}/shaders/compatible_preprocess_math.glsl"
            "${CMAKE_CURRENT_SOURCE_DIR}/shaders/compatible_sampling.glsl")
endforeach()
crossvmaf_compile_shader(crossvmaf_speed_chroma_vulkan
    src/metrics/speed_chroma/shaders/compatible_local_filter.comp
    speed_chroma_compatible_local3_fused_spv OUTPUT_NAME speed_chroma_compatible_local3_fused
    DEFINES CROSSVMAF_SPEED_CHROMA_LOCAL3_FUSED=1
    DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/shaders/integer_binary.glsl"
        "${CMAKE_CURRENT_SOURCE_DIR}/shaders/compatible_preprocess_math.glsl")
foreach(phase IN ITEMS 2 6 3 7 4 12 13 14 1 5 8 9 10 11)
    if(phase EQUAL 1 OR phase EQUAL 3 OR phase EQUAL 7 OR phase EQUAL 12 OR phase EQUAL 13)
        set(compatible_local_size 32)
    elseif(phase EQUAL 6)
        set(compatible_local_size 256)
    else()
        set(compatible_local_size 64)
    endif()
    crossvmaf_compile_shader(crossvmaf_speed_chroma_vulkan
        src/metrics/speed_chroma/shaders/compatible_score.comp
        speed_chroma_compatible_${phase}_wave_spv
        OUTPUT_NAME speed_chroma_compatible_${phase}_wave
        DEFINES CROSSVMAF_SPEED_CHROMA_PIPELINE=${phase} CROSSVMAF_SPEED_CHROMA_STREAMING_WAVE=1
        EXPECTED_LOCAL_SIZE_X ${compatible_local_size}
        DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/shaders/integer_binary.glsl"
            "${CMAKE_CURRENT_SOURCE_DIR}/shaders/compatible_covariance.glsl"
            "${CMAKE_CURRENT_SOURCE_DIR}/shaders/compatible_covariance_fallback.glsl"
            "${CMAKE_CURRENT_SOURCE_DIR}/shaders/compatible_covariance_plan.glsl"
            "${CMAKE_CURRENT_SOURCE_DIR}/shaders/compatible_covariance_bounds.glsl"
            "${CMAKE_CURRENT_SOURCE_DIR}/shaders/compatible_covariance_sparse.glsl"
            "${CMAKE_CURRENT_SOURCE_DIR}/shaders/compatible_eigen.glsl")
endforeach()

crossvmaf_compile_shader(
    crossvmaf_speed_chroma_vulkan
    src/metrics/speed_chroma/shaders/scale.comp
    speed_chroma_scale_spv
    DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/shaders/sampling.glsl"
    MAX_UDIV_COUNT 0
    OUTPUT_NAME speed_chroma_scale)
crossvmaf_compile_shader(crossvmaf_speed_chroma_vulkan src/metrics/speed_chroma/shaders/vertical_filter.comp speed_chroma_filter_vertical_spv
    OUTPUT_NAME speed_chroma_filter_vertical
    DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/shaders/binary32_product.glsl")
crossvmaf_compile_shader(crossvmaf_speed_chroma_vulkan src/metrics/speed_chroma/shaders/antialias.comp speed_chroma_antialias_fused_spv
    OUTPUT_NAME speed_chroma_antialias_fused
    DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/shaders/binary32_product.glsl")
crossvmaf_compile_shader(
    crossvmaf_speed_chroma_vulkan
    src/metrics/speed_chroma/shaders/antialias.comp
    speed_chroma_antialias_identity_spv
    OUTPUT_NAME speed_chroma_antialias_identity
    DEFINES CROSSVMAF_SPEED_CHROMA_IDENTITY_SCALE=1
    DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/shaders/sampling.glsl"
        "${CMAKE_CURRENT_SOURCE_DIR}/shaders/binary32_product.glsl"
    MAX_UDIV_COUNT 0)
crossvmaf_compile_shader(
    crossvmaf_speed_chroma_vulkan
    src/metrics/speed_chroma/shaders/antialias.comp
    speed_chroma_antialias_identity_products_spv
    OUTPUT_NAME speed_chroma_antialias_identity_products
    DEFINES
        CROSSVMAF_SPEED_CHROMA_IDENTITY_SCALE=1
        CROSSVMAF_SPEED_CHROMA_IDENTITY_PRODUCTS=1
    DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/shaders/sampling.glsl"
        "${CMAKE_CURRENT_SOURCE_DIR}/shaders/binary32_product.glsl"
    MAX_UDIV_COUNT 0)
crossvmaf_compile_shader(crossvmaf_speed_chroma_vulkan src/metrics/speed_chroma/shaders/local_filter.comp speed_chroma_local_horizontal_spv
    OUTPUT_NAME speed_chroma_local_horizontal
    DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/shaders/binary32_product.glsl")
crossvmaf_compile_shader(
    crossvmaf_speed_chroma_vulkan
    src/metrics/speed_chroma/shaders/score.comp
    speed_chroma_means_spv
    OUTPUT_NAME speed_chroma_means
    DEFINES
        CROSSVMAF_SPEED_CHROMA_PIPELINE=1
        CROSSVMAF_SPEED_CHROMA_MEANS_LOCAL_SIZE=32
    EXPECTED_LOCAL_SIZE_X 32
    DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/shaders/mean.glsl")
crossvmaf_compile_shader(
    crossvmaf_speed_chroma_vulkan
    src/metrics/speed_chroma/shaders/score.comp
    speed_chroma_compact_tridiagonal_spv
    OUTPUT_NAME speed_chroma_compact_tridiagonal
    DEFINES
        CROSSVMAF_SPEED_CHROMA_PIPELINE=2
        CROSSVMAF_SPEED_CHROMA_COMPACT_TRIDIAGONAL_LOCAL_SIZE=64
    EXPECTED_LOCAL_SIZE_X 64
    MAX_UDIV_COUNT 3
    AUDIT_COMPACT_COOPERATIVE)
crossvmaf_compile_shader(
    crossvmaf_speed_chroma_vulkan
    src/metrics/speed_chroma/shaders/score.comp
    speed_chroma_compact_tridiagonal_wave_spv
    OUTPUT_NAME speed_chroma_compact_tridiagonal_wave
    DEFINES
        CROSSVMAF_SPEED_CHROMA_PIPELINE=2
        CROSSVMAF_SPEED_CHROMA_COMPACT_TRIDIAGONAL_LOCAL_SIZE=64
        CROSSVMAF_SPEED_CHROMA_STREAMING_WAVE=1
    EXPECTED_LOCAL_SIZE_X 64
    MAX_UDIV_COUNT 3
    AUDIT_COMPACT_COOPERATIVE)
crossvmaf_compile_shader(
    crossvmaf_speed_chroma_vulkan
    src/metrics/speed_chroma/shaders/score.comp
    speed_chroma_exact_regularity_spv
    OUTPUT_NAME speed_chroma_exact_regularity
    DEFINES CROSSVMAF_SPEED_CHROMA_PIPELINE=6
    EXPECTED_LOCAL_SIZE_X 32
    AUDIT_EXACT_WIDE_SHARED)
crossvmaf_compile_shader(
    crossvmaf_speed_chroma_vulkan
    src/metrics/speed_chroma/shaders/score.comp
    speed_chroma_exact_regularity_wave_spv
    OUTPUT_NAME speed_chroma_exact_regularity_wave
    DEFINES
        CROSSVMAF_SPEED_CHROMA_PIPELINE=6
        CROSSVMAF_SPEED_CHROMA_STREAMING_WAVE=1
    EXPECTED_LOCAL_SIZE_X 32
    AUDIT_EXACT_WIDE_SHARED)
crossvmaf_compile_shader(
    crossvmaf_speed_chroma_vulkan
    src/metrics/speed_chroma/shaders/score.comp
    speed_chroma_compact_blocks_spv
    OUTPUT_NAME speed_chroma_compact_blocks
    DEFINES
        CROSSVMAF_SPEED_CHROMA_PIPELINE=3
        CROSSVMAF_SPEED_CHROMA_BLOCK_STATISTICS_LOCAL_SIZE=32
    EXPECTED_LOCAL_SIZE_X 32
    MAX_UDIV_COUNT 4
    AUDIT_BLOCK_TRANSFORMED_SHARED)
crossvmaf_compile_shader(
    crossvmaf_speed_chroma_vulkan
    src/metrics/speed_chroma/shaders/score.comp
    speed_chroma_block_statistics_scalar_spv
    OUTPUT_NAME speed_chroma_block_statistics_scalar
    DEFINES CROSSVMAF_SPEED_CHROMA_PIPELINE=7
    EXPECTED_LOCAL_SIZE_X 64
    MAX_UDIV_COUNT 4
    AUDIT_BLOCK_SCALAR
    DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/shaders/quadratic.glsl")
crossvmaf_compile_shader(
    crossvmaf_speed_chroma_vulkan
    src/metrics/speed_chroma/shaders/score.comp
    speed_chroma_block_statistics_scalar_wave_spv
    OUTPUT_NAME speed_chroma_block_statistics_scalar_wave
    DEFINES
        CROSSVMAF_SPEED_CHROMA_PIPELINE=7
        CROSSVMAF_SPEED_CHROMA_STREAMING_WAVE=1
    EXPECTED_LOCAL_SIZE_X 64
    MAX_UDIV_COUNT 4
    AUDIT_BLOCK_SCALAR
    DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/shaders/quadratic.glsl")
crossvmaf_compile_shader(
    crossvmaf_speed_chroma_vulkan
    src/metrics/speed_chroma/shaders/score.comp
    speed_chroma_compact_blocks_wave_spv
    OUTPUT_NAME speed_chroma_compact_blocks_wave
    DEFINES
        CROSSVMAF_SPEED_CHROMA_PIPELINE=3
        CROSSVMAF_SPEED_CHROMA_BLOCK_STATISTICS_LOCAL_SIZE=32
        CROSSVMAF_SPEED_CHROMA_STREAMING_WAVE=1
    EXPECTED_LOCAL_SIZE_X 32
    MAX_UDIV_COUNT 4
    AUDIT_BLOCK_TRANSFORMED_SHARED)
crossvmaf_compile_shader(
    crossvmaf_speed_chroma_vulkan
    src/metrics/speed_chroma/shaders/score.comp
    speed_chroma_finalize_spv
    OUTPUT_NAME speed_chroma_finalize
    DEFINES CROSSVMAF_SPEED_CHROMA_PIPELINE=4
    EXPECTED_LOCAL_SIZE_X 64)
crossvmaf_compile_shader(
    crossvmaf_speed_chroma_vulkan
    src/metrics/speed_chroma/shaders/score.comp
    speed_chroma_finalize_wave_spv
    OUTPUT_NAME speed_chroma_finalize_wave
    DEFINES
        CROSSVMAF_SPEED_CHROMA_PIPELINE=4
        CROSSVMAF_SPEED_CHROMA_STREAMING_WAVE=1
    EXPECTED_LOCAL_SIZE_X 64)
crossvmaf_compile_shader(
    crossvmaf_speed_chroma_vulkan
    src/metrics/speed_chroma/shaders/score.comp
    speed_chroma_covariance_spv
    OUTPUT_NAME speed_chroma_covariance
    DEFINES CROSSVMAF_SPEED_CHROMA_PIPELINE=5
    DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/shaders/covariance.glsl"
    EXPECTED_LOCAL_SIZE_X 64)
