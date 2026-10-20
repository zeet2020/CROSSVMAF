#ifndef CROSSVMAF_COMPATIBLE_PREPROCESS_MATH
#define CROSSVMAF_COMPATIBLE_PREPROCESS_MATH
#include "integer_binary.glsl"
uvec2 pp_add(uvec2 a, uvec2 b) { return uvec2(b32_add(a.x, b.x), 0u); }
uvec2 pp_sub(uvec2 a, uvec2 b) { return uvec2(b32_sub(a.x, b.x), 0u); }
uvec2 pp_mul(uvec2 a, uvec2 b) { return uvec2(b32_mul(a.x, b.x), 0u); }
#endif
