add_library(crossvmaf_motion3_reference STATIC
    reference.cpp
)
crossvmaf_use_project_headers(crossvmaf_motion3_reference)
crossvmaf_configure_target(crossvmaf_motion3_reference)
target_link_libraries(crossvmaf_motion3_reference PUBLIC crossvmaf_numeric crossvmaf_frame)

add_library(crossvmaf_motion3_vulkan STATIC
    vulkan.cpp
)
crossvmaf_use_project_headers(crossvmaf_motion3_vulkan)
crossvmaf_configure_target(crossvmaf_motion3_vulkan)
target_link_libraries(crossvmaf_motion3_vulkan PUBLIC crossvmaf_gpu crossvmaf_numeric crossvmaf_frame volk::volk)
target_compile_definitions(crossvmaf_motion3_vulkan PRIVATE VK_NO_PROTOTYPES)

crossvmaf_compile_shader(crossvmaf_motion3_vulkan src/metrics/motion3/shaders/filter_sad.comp motion3_filter_sad_spv)
crossvmaf_compile_shader(crossvmaf_motion3_vulkan src/metrics/motion3/shaders/reduce.comp motion3_reduce_spv)
crossvmaf_compile_shader(crossvmaf_motion3_vulkan src/metrics/motion3/shaders/finalize.comp motion3_finalize_spv)
crossvmaf_compile_shader(crossvmaf_motion3_vulkan src/metrics/motion3/shaders/temporal.comp motion3_temporal_spv)

foreach(variant IN ITEMS symmetric narrow sad32 optimized symmetric_unrolled optimized_unrolled)
    if(variant MATCHES "^optimized")
        set(variant_defines CROSSVMAF_MOTION3_SYMMETRIC=1 CROSSVMAF_MOTION3_NARROW=1 CROSSVMAF_MOTION3_SAD32=1)
    elseif(variant MATCHES "^symmetric")
        set(variant_defines CROSSVMAF_MOTION3_SYMMETRIC=1)
    else()
        string(TOUPPER "${variant}" variant_upper)
        set(variant_defines "CROSSVMAF_MOTION3_${variant_upper}=1")
    endif()
    if(variant MATCHES "unrolled")
        list(APPEND variant_defines CROSSVMAF_MOTION3_UNROLLED=1)
    endif()
    crossvmaf_compile_shader(crossvmaf_motion3_vulkan src/metrics/motion3/shaders/filter_sad.comp
        motion3_filter_${variant}_spv OUTPUT_NAME motion3_filter_${variant} DEFINES ${variant_defines})
endforeach()
crossvmaf_compile_shader(crossvmaf_motion3_vulkan src/metrics/motion3/shaders/tail.comp
    motion3_tail_spv OUTPUT_NAME motion3_tail EXPECTED_LOCAL_SIZE_X 256)

foreach(lanes IN ITEMS 32 64 128)
    crossvmaf_compile_shader(crossvmaf_motion3_vulkan src/metrics/motion3/shaders/tail.comp
        motion3_tail${lanes}_spv OUTPUT_NAME motion3_tail${lanes}
        DEFINES CROSSVMAF_MOTION3_TAIL_LANES=${lanes} EXPECTED_LOCAL_SIZE_X ${lanes})
endforeach()
