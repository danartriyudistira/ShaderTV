// Common effects library for ShaderTV
// cc5: Invert + Flicker Speed
// cc6: RGB Shift + Glitch + Speed
// cc7: Mirror Variable
// cc8: Combined Color Effects

vec3 hsv2rgb(vec3 c) {
  vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
  vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
  return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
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

vec3 applyRGBShift(vec3 col, vec2 uv, float amount, float time) {
  // amount 0-0.33: rgb shift strength
  float shiftAmount = clamp(amount * 3.0, 0.0, 1.0) * 0.02;
  float offset = sin(time * 2.0) * shiftAmount;

  // Simple chromatic aberration simulation
  vec3 shifted;
  shifted.r = col.r;
  shifted.g = col.g;
  shifted.b = col.b;

  // Shift based on UV position
  float d = length(uv - 0.5);
  shifted.r = mix(col.r, col.r + offset * d, 1.0);
  shifted.b = mix(col.b, col.b - offset * d, 1.0);

  return shifted;
}

vec3 applyGlitch(vec3 col, vec2 uv, float amount, float time) {
  // amount 0.33-0.66: glitch intensity (after rgb shift)
  float intensity = clamp((amount - 0.33) * 3.0, 0.0, 1.0);

  if (intensity < 0.01) return col;

  // Horizontal glitch bars
  float glitchLine = step(0.98 - intensity * 0.3, fract(uv.y * 20.0 + time * 5.0));
  float glitchOffset = glitchLine * intensity * 0.1;

  // Random displacement
  float r = fract(sin(dot(vec2(floor(uv.y * 50.0), 0.0), vec2(12.9898, 78.233))) * 43758.5453);
  if (r > 1.0 - intensity * 0.3) {
    glitchOffset += (r - 0.5) * intensity * 0.2;
  }

  // Apply glitch (sample at displaced position)
  vec3 glitched = col;
  glitched.r = mix(col.r, glitched.r + glitchOffset, intensity);
  glitched.g = mix(col.g, glitched.g - glitchOffset * 0.5, intensity);

  return glitched;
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
  result = applyRGBShift(result, uv, cc6, time);
  result = applyGlitch(result, uv, cc6, time);
  result = applyMirror(result, uv, cc7);
  result = applyColorEffects(result, cc8, time);

  return result;
}
