#ifndef CROSSVMAF_COMPATIBLE_PREPROCESS_MATH
#define CROSSVMAF_COMPATIBLE_PREPROCESS_MATH
#include "integer_binary.glsl"
uint pp_sample_words() { return speed_packed32 != 0u ? 1u : 2u; }
#define PP_LOAD(buffer_name, sample_index) uvec2(buffer_name.values[(sample_index) * pp_sample_words()], 0u)
#define PP_STORE(buffer_name, sample_index, sample_value) { uint pp_index = (sample_index) * pp_sample_words(); buffer_name.values[pp_index] = (sample_value).x; if (speed_packed32 == 0u) buffer_name.values[pp_index + 1u] = 0u; }
uvec2 pp_add(uvec2 a, uvec2 b) { return uvec2(b32_add(a.x, b.x), 0u); }
uvec2 pp_sub(uvec2 a, uvec2 b) { return uvec2(b32_sub(a.x, b.x), 0u); }
uvec2 pp_mul(uvec2 a, uvec2 b) { return uvec2(b32_mul(a.x, b.x), 0u); }
#endif
