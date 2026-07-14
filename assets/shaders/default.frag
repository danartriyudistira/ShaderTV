#include <flutter/runtime_effect.glsl>
#include "effects.glsl"

uniform float u_time;
uniform vec2  u_resolution;
uniform float u_bpm;
uniform float u_cc1;
uniform float u_cc2;
uniform float u_cc3;
uniform float u_cc4;
uniform float u_cc5;
uniform float u_cc6;
uniform float u_cc7;
uniform float u_cc8;
uniform float u_trigger_count;
uniform float u_trigger_type[6];
uniform float u_trigger_seed[6];
uniform float u_trigger_pitch[6];
uniform float u_trigger_velocity[6];
uniform float u_trigger_age[6];

out vec4 fragColor;

float hash(vec2 p) {
  return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

vec3 basePattern(vec2 uv) {
  float size  = 8.0 + u_cc3 * 14.0;
  float speed = 0.2 + u_cc1 * 1.0;
  float lines = 2.0 + u_cc3 * 8.0;
  float distort = u_cc4 * 0.3;

  vec2 p1 = uv * size;
  vec2 p2 = fract(p1) - 0.5;
  float rnd = hash(floor(p1));

  float phi = rnd * 6.28318 + u_time * speed;
  float c = cos(phi);
  float s = sin(phi);

  vec2 p3 = vec2(p2.x * c - p2.y * s, p2.x * s + p2.y * c);
  p3.y += sin(p3.x * 5.0 + u_time * speed * 2.0) * distort;

  float rep = fract(rnd * 13.285) * (lines - 2.0) + 2.0;
  float gr = fract(p3.y * rep + u_time * speed * 0.5);
  float line = clamp((0.2 - abs(0.5 - gr)) * size * 0.8 / rep, 0.0, 1.0);
  line *= max(0.0, 1.0 - length(p2) * 0.4);

  vec2 bd = (0.5 - abs(p2)) * size - 2.0;
  float border = clamp(min(bd.x, bd.y), 0.0, 1.0);
  float cVal = line * border;

  float glow = exp(-length(p2) * 3.0) * 0.3;
  cVal = max(cVal, glow * 0.5);

  float hue = rnd * 0.3 + u_time * 0.01;
  vec3 bg = vec3(0.02, 0.01, 0.05);
  vec3 fg = hsv2rgb(vec3(hue, 0.4, 0.8));

  return mix(bg, fg, cVal * 0.6);
}

void main() {
  vec2 uv = FlutterFragCoord().xy / u_resolution;
  uv.x *= u_resolution.x / u_resolution.y;

  vec3 col = basePattern(uv);

  float decayTime = 0.5 + u_cc2 * 2.5;
  float spread = 0.1 + u_cc3 * 0.6;
  float chaos = u_cc4;

  for (int i = 0; i < 6; i++) {
    if (float(i) >= u_trigger_count) break;

    float age = u_trigger_age[i];
    float lifetime = max(0.0, 1.0 - age / decayTime);
    if (lifetime <= 0.0) continue;

    float seed = u_trigger_seed[i];
    float pitch = u_trigger_pitch[i];
    float vel = u_trigger_velocity[i];

    vec2 trigPos = vec2(seed, pitch);
    float d = distance(uv, trigPos);
    float spatial = 1.0 - smoothstep(0.0, spread, d);

    float w = vel * u_cc1 * lifetime * lifetime * spatial;
    if (w < 0.005) continue;

    float t = u_trigger_type[i];

    if (t < 1.5) {
      col = mix(col, vec3(1.0) - col, w * 0.8);
    } else if (t < 2.5) {
      float c = 0.15 + (1.0 - w * 0.7) * 3.0;
      col = mix(col, pow(col + 0.001, vec3(c)), w);
    } else if (t < 3.5) {
      vec2 offset = vec2(
        sin(uv.y * 30.0 + seed * 100.0 + u_time * 4.0) * w * spread * 0.08,
        cos(uv.x * 30.0 + seed * 100.0 + u_time * 4.0) * w * spread * 0.08
      );
      vec3 dc = basePattern(uv + offset);
      col = mix(col, dc, w * 0.6);
    } else if (t < 4.5) {
      vec3 mc = basePattern(vec2(1.0 - uv.x, uv.y));
      col = mix(col, mc, w * 0.6);
    } else {
      col = mix(col, hsv2rgb(vec3(seed + chaos * 0.2, 0.7, 1.0)), w * 0.5);
    }
  }

  // Apply post-processing effects
  col = applyAllEffects(col, uv, u_cc5, u_cc6, u_cc7, u_cc8, u_time);

  fragColor = vec4(col, 1.0);
}
