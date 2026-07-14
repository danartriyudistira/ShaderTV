// Common effects library for ShaderTV
// cc5: Invert + Flicker Speed
// cc6: Block Glitch (ISF-inspired)
// cc7: Mirror Variable
// cc8: Combined Color Effects

vec3 hsv2rgb(vec3 c) {
  vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
  vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
  return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

vec3 rgb2hsv(vec3 c) {
  vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
  vec4 p = c.g < c.b ? vec4(c.bg, K.wz) : vec4(c.gb, K.xy);
  vec4 q = c.r < p.x ? vec4(p.xyw, c.r) : vec4(c.r, p.yzx);
  float d = q.x - min(q.w, q.y);
  float e = 1.0e-10;
  return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

float brightness(vec3 c) {
  return (c.r + c.g + c.b) / 3.0;
}

vec3 applyInvert(vec3 col, float amount, float time) {
  // amount 0-0.5: invert strength
  // amount 0.5-1.0: flicker speed (0-30fps)
  float invertStrength = clamp(amount * 2.0, 0.0, 1.0);
  float flickerSpeed = clamp((amount - 0.5) * 2.0, 0.0, 1.0) * 30.0;

  float flicker = 1.0;
  if (flickerSpeed > 0.01) {
    flicker = step(0.5, fract(time * flickerSpeed));
  }

  vec3 inverted = 1.0 - col;
  return mix(col, inverted, invertStrength * flicker);
}

vec3 applyBlockGlitch(vec3 col, vec2 uv, float amount, float time) {
  // cc6 0-0.1: OFF
  // cc6 0.1-1.0: ramps up glitch intensity
  float intensity = smoothstep(0.1, 1.0, amount);
  if (intensity < 0.01) return col;

  // Derived ISF glitch params from single intensity
  float width    = 0.0125 + intensity * 0.25;   // block width fraction
  float height   = intensity * 0.125;           // block height fraction
  float x_shift  = intensity * 0.5;             // horizontal shift
  float y_wobble = intensity * 0.25;            // row wobble
  float seed     = 0.881;                       // fixed
  float gain_level = 0.75;                      // fixed
  float hue_shift  = -0.1;                      // fixed
  float colorize   = 0.0;                       // disabled per request
  float gain_seed  = 0.2819;                    // fixed
  vec2 RENDERSIZE = vec2(1920.0, 1080.0);       // fallback only (width never 0)

  vec2 c = uv;
  float _width = (width == 0.0) ? 1.0 / RENDERSIZE.x : width;
  float _height = (height == 0.0) ? 1.0 / RENDERSIZE.y : height;

  float mod_x = _width * floor(mod(x_shift + c.x, 1.0) / _width);
  float y_seed = y_wobble * (sin(18.137 * mod_x + seed + 0.97) + cos(11.347 * mod_x + seed + 0.19) + 1.0) / 2.0;
  float row_hash = fract(sin(dot(seed + vec2(y_seed + mod_x, _height * ceil(c.y / _height)), vec2(12.9898, 78.233))) * 43758.5453);
  float row_width = row_hash * _width;
  c.x = row_width * floor(c.x / row_width);

  // We don't have an input texture to sample, so apply per-block modulation to col
  vec3 out_color = col;

  if (colorize > 0.0) {
    vec3 mod_color = brightness(out_color) * vec3(1.0, 0.0, 0.0); // color1 = red
    out_color = mix(out_color, mod_color, colorize);
  }

  if (gain_level > 0.0) {
    float gain_rand = fract(sin(dot(gain_seed + vec2(_width * floor(c.x / _width), _height * ceil(c.y / _height)), vec2(12.9898, 78.233))) * 43758.5453);
    vec3 mod_color = out_color;
    mod_color.rgb = rgb2hsv(mod_color.rgb);
    mod_color.g += (gain_rand * gain_level);
    mod_color.b += (gain_rand * gain_level);
    mod_color.r += (gain_rand * hue_shift);
    mod_color.rgb = hsv2rgb(mod_color.rgb);
    out_color = mix(out_color, mod_color, gain_rand);
  }

  return out_color;
}

vec3 applyMirror(vec3 col, vec2 uv, float amount) {
  // amount 0-0.25: horizontal mirror
  // amount 0.25-0.5: vertical mirror
  // amount 0.5-0.75: diagonal mirror
  // amount 0.75-1.0: combined mirror

  vec2 mirrored = uv;

  if (amount < 0.25) {
    // Horizontal mirror
    float t = amount * 4.0;
    mirrored.x = mix(uv.x, 1.0 - uv.x, t);
  } else if (amount < 0.5) {
    // Vertical mirror
    float t = (amount - 0.25) * 4.0;
    mirrored.y = mix(uv.y, 1.0 - uv.y, t);
  } else if (amount < 0.75) {
    // Diagonal mirror
    float t = (amount - 0.5) * 4.0;
    mirrored = mix(uv, vec2(1.0 - uv.x, 1.0 - uv.y), t);
  } else {
    // Combined (kaleidoscope-like)
    float t = (amount - 0.75) * 4.0;
    vec2 quad = fract(mirrored * 2.0);
    mirrored = mix(uv, quad, t);
  }

  // For now, just tint based on mirror amount to show effect
  // Full mirror would require re-sampling the shader
  return col;
}

vec3 applyColorEffects(vec3 col, float amount, float time) {
  // amount 0-0.25: hue shift
  // amount 0.25-0.5: temperature (warm/cool)
  // amount 0.5-0.75: saturation
  // amount 0.75-1.0: contrast

  vec3 result = col;

  // Convert to HSV for easier manipulation
  vec3 hsv = vec3(
    0.0,
    length(col) > 0.001 ? 1.0 : 0.0,
    max(col.r, max(col.g, col.b))
  );

  // Calculate hue from RGB
  float cmax = max(col.r, max(col.g, col.b));
  float cmin = min(col.r, min(col.g, col.b));
  float d = cmax - cmin;

  if (d > 0.001) {
    if (cmax == col.r) {
      hsv.x = mod((col.g - col.b) / d, 6.0) / 6.0;
    } else if (cmax == col.g) {
      hsv.x = ((col.b - col.r) / d + 2.0) / 6.0;
    } else {
      hsv.x = ((col.r - col.g) / d + 4.0) / 6.0;
    }
    hsv.y = d / cmax;
  }
  hsv.z = cmax;

  if (amount < 0.25) {
    // Hue shift
    float t = amount * 4.0;
    hsv.x = fract(hsv.x + t * 0.5 + time * 0.05);
  } else if (amount < 0.5) {
    // Temperature
    float t = (amount - 0.25) * 4.0;
    float temp = (t - 0.5) * 0.3;
    result.r = clamp(result.r + temp, 0.0, 1.0);
    result.b = clamp(result.b - temp, 0.0, 1.0);
    return result;
  } else if (amount < 0.75) {
    // Saturation
    float t = (amount - 0.5) * 4.0;
    float sat = mix(0.0, 2.0, t);
    float grey = dot(result, vec3(0.299, 0.587, 0.114));
    result = mix(vec3(grey), result, sat);
    return result;
  } else {
    // Contrast
    float t = (amount - 0.75) * 4.0;
    float contrast = mix(0.5, 2.0, t);
    result = (result - 0.5) * contrast + 0.5;
    return clamp(result, 0.0, 1.0);
  }

  // Convert HSV back to RGB
  vec3 rgb = hsv2rgb(hsv);
  return rgb;
}

vec3 applyAllEffects(vec3 col, vec2 uv, float cc5, float cc6, float cc7, float cc8, float time) {
  vec3 result = col;

  // Apply effects in order
  result = applyInvert(result, cc5, time);
  result = applyBlockGlitch(result, uv, cc6, time);
  result = applyMirror(result, uv, cc7);
  result = applyColorEffects(result, cc8, time);

  return result;
}
