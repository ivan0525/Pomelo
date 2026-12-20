#include <flutter/runtime_effect.glsl>

// Optical Liquid Glass fragment shader ported from bilalgursen/liquid-glass (MIT)
// for Flutter 3.44 / Impeller ui.ImageFilter.shader.
//
// Uniform layout:
//   0..1   u_size          (auto-populated by Impeller with bound texture size)
//   2..5   u_bounds        (physical px: left, top, width, height)
//   6      u_cornerRadius  (physical px)
//   7      u_bevel         (physical px bevel width)
//   8      u_refract       (physical px rim pull / bend)
//   9      u_dispersion    (spectral split fraction along bend, e.g. 0.08 - 0.25)
//   10     u_magnify       (interior convex magnification, e.g. 0.0 - 0.14)
//   11     u_saturation    (backdrop saturation lift, e.g. 1.0 - 1.65)
//   12     u_frost         (0.0 = crystal clear glass, 1.0 = flat frosted pill)
//   13..16 u_tint          (rgb = tint/frost color, a = isDark 0.0 or 1.0)
//   17     u_tintAlpha     (clear-state tint cover 0.0 - 0.7)
//   18..21 u_optics        (rimIntensity, topReflection, innerShading, causticStrength)
//   22..23 u_bezelMeta     (bezelShine 0.0 - 1.0, dpr)
uniform vec2 u_size;
uniform vec4 u_bounds;
uniform float u_cornerRadius;
uniform float u_bevel;
uniform float u_refract;
uniform float u_dispersion;
uniform float u_magnify;
uniform float u_saturation;
uniform float u_frost;
uniform vec4 u_tint;
uniform float u_tintAlpha;
uniform vec4 u_optics;
uniform vec2 u_bezelMeta;

uniform sampler2D u_texture_input;

out vec4 frag_color;

float roundRect(vec2 p, vec2 halfSize, float r) {
  float rr = min(r, min(halfSize.x, halfSize.y));
  vec2 q = abs(p) - halfSize + vec2(rr);
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - rr;
}

float bevelHeight(vec2 p, vec2 halfSize, float r, float bevel) {
  float t = pow(max(clamp(-roundRect(p, halfSize, r) / max(bevel, 1.0), 0.0, 1.0), 0.0001), 1.0 / 1.4);
  return sqrt(max(0.0, 1.0 - (1.0 - t) * (1.0 - t)));
}

float dim1(float k) {
  return pow(max(clamp(k, 0.0, 1.0), 0.0001), 1.0 / 2.2);
}

vec3 dim3(vec3 k) {
  return pow(max(clamp(k, 0.0, 1.0), vec3(0.0001)), vec3(1.0 / 2.2));
}

vec3 sampleBackdrop(vec2 px, vec2 texSize) {
  vec2 uv = clamp(px / texSize, vec2(0.0005), vec2(0.9995));
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(u_texture_input, uv).rgb;
}

void main() {
  vec2 texSize = max(u_size, vec2(1.0));
  vec2 fragPx = FlutterFragCoord().xy;

  vec2 boxSize = max(u_bounds.zw, vec2(2.0));
  bool isFullScreen = (texSize.x > boxSize.x * 1.15) || (texSize.y > boxSize.y * 1.15);
  vec2 center = isFullScreen ? (u_bounds.xy + boxSize * 0.5) : (texSize * 0.5);
  vec2 halfSize = boxSize * 0.5;
  vec2 p = fragPx - center;

  float r = min(u_cornerRadius, min(halfSize.x, halfSize.y));
  float dist = roundRect(p, halfSize, r);

  if (dist > 1.5) {
    frag_color = vec4(sampleBackdrop(fragPx, texSize), 1.0);
    return;
  }

  float dpr = max(u_bezelMeta.y, 1.0);
  float bevel = max(u_bevel, 2.0);
  float frost = clamp(u_frost, 0.0, 1.0);
  float clear = 1.0 - frost;
  float isDark = u_tint.a;

  // Height field and surface normal (exact curve from bilalgursen/liquid-glass).
  float scale = max(bevel / 62.0, dpr * 0.16);
  float e = 1.25 * scale;
  float h = bevelHeight(p, halfSize, r, bevel);
  vec2 grad = vec2(
    bevelHeight(p + vec2(e, 0.0), halfSize, r, bevel) - h,
    bevelHeight(p + vec2(0.0, e), halfSize, r, bevel) - h
  ) / max(e, 0.001);
  vec3 normal = normalize(vec3(-grad * 42.0 * scale, 1.0));
  float depth = clamp(1.0 - h, 0.0, 1.0);

  // Smooth outward normal from rounded box SDF (corners rounded to at least bevel).
  float fieldR = min(max(r, bevel * 0.45), min(halfSize.x, halfSize.y));
  float fd = roundRect(p, halfSize, fieldR);
  vec2 dir = vec2(
    roundRect(p + vec2(e, 0.0), halfSize, fieldR) - fd,
    roundRect(p + vec2(0.0, e), halfSize, fieldR) - fd
  );
  float dLen = length(dir);
  dir = dLen > 0.0001 ? (dir / dLen) : vec2(0.0, -1.0);

  // Glisse bezel bend with 7-tap smooth spectral dispersion.
  float x = clamp(-dist / bevel, 0.0, 1.0);
  float pull = u_refract * clear * (1.0 - sqrt(max(0.0, (2.0 - x) * x)));
  vec2 base = center + p / (u_magnify * clear * h + 1.0) - dir * pull;
  vec2 spread = dir * pull * u_dispersion * clear;

  vec3 glass;
  if (dot(spread, spread) >= 0.16) {
    vec3 a = sampleBackdrop(base + spread, texSize);
    vec3 b = sampleBackdrop(base + spread * 0.6667, texSize);
    vec3 c = sampleBackdrop(base + spread * 0.3333, texSize);
    vec3 d = sampleBackdrop(base, texSize);
    vec3 f = sampleBackdrop(base - spread * 0.3333, texSize);
    vec3 g = sampleBackdrop(base - spread * 0.6667, texSize);
    vec3 k = sampleBackdrop(base - spread, texSize);
    glass = vec3(
      (a.r + b.r * 0.6667 + c.r * 0.3333) * 0.5,
      (b.g * 0.3333 + c.g * 0.6667 + d.g + f.g * 0.6667 + g.g * 0.3333) / 3.0,
      (f.b * 0.3333 + g.b * 0.6667 + k.b) * 0.5
    );
  } else {
    glass = sampleBackdrop(base, texSize);
  }

  // Backdrop saturation vibrancy lift.
  if (u_saturation != 1.0) {
    float luma = dot(glass, vec3(0.2126, 0.7152, 0.0722));
    glass = clamp(mix(vec3(luma), glass, u_saturation), 0.0, 1.0);
  }

  float ny = p.y / max(halfSize.y, 1.0);
  float nx = p.x / max(halfSize.x, 1.0);

  // Subtle neutral top reflection & luminous upper meniscus sheen.
  float topMask = (1.0 - smoothstep(-0.35, 0.35, ny)) * (1.0 - nx * 0.10) * clear;
  float topCool = topMask * u_optics.y * 0.22;
  glass *= dim3(1.0 - vec3(0.90, 0.90, 0.78) * topCool);

  // Optional clear-state tint (dock/sheets/dark surfaces) and resting frost pill blend.
  glass = mix(glass, u_tint.rgb, clamp(u_tintAlpha * clear, 0.0, 0.78));
  glass = mix(glass, u_tint.rgb, frost);

  // Soft upper crystalline sheen in light mode so glass reads luminous and airy.
  float sheen = (1.0 - smoothstep(-1.0, 0.05, ny)) * u_optics.y * (isDark > 0.5 ? 0.22 : 0.48) * clear;
  glass += vec3(1.0) * sheen;

  // 3-layer optical inner shading (delicate 3D thickness without muddying the face).
  float up = clamp(-dir.y, 0.0, 1.0);
  float right = clamp(dir.x, 0.0, 1.0);
  float left = clamp(-dir.x, 0.0, 1.0);
  float down = clamp(dir.y, 0.0, 1.0);
  float inner = u_optics.z * clear * (isDark > 0.5 ? 0.65 : 0.85);

  float innerBand = smoothstep(bevel * -0.18, bevel * -0.02, dist);
  glass *= dim1(1.0 - innerBand * (up * 0.85 + left * 0.55 + right * 0.28 + down * 0.12) * inner * 1.15);

  float deepBand = smoothstep(bevel * -0.62, bevel * -0.12, dist);
  glass *= dim1(1.0 - deepBand * left * inner * 0.85);

  float hx = (dist + bevel * 0.42) / max(bevel * 0.24, 0.5);
  float ring = exp(-(hx * hx));
  glass *= dim1(1.0 - ring * (right * 0.7 + up * 0.45 + left * 0.35 + down * 0.25) * inner * 0.80);

  // Studio rim light + subtle Fresnel (focused crisp edge, never a milky wash).
  float fresnel = pow(max(clamp(1.0 - normal.z, 0.0, 1.0), 0.0001), 6.0);
  float rimW = max(dpr * 0.85, scale * 0.75);
  float rimLine = 1.0 - smoothstep(0.0, rimW * 1.5, abs(dist + rimW * 1.4));
  float fallRatio = p.y / max(30.0 * scale, 1.0);
  float fall = exp(-(fallRatio * fallRatio));
  float studio = right * right * fall * 0.85 + down * down * 0.28 + left * left * 0.55 + up * up * 0.45;
  glass += vec3(1.0) * (rimLine * studio * u_optics.x + fresnel * right * 0.06 * step(0.001, u_optics.x)) * clear;

  // Warm caustic bounce inside the bottom rim.
  glass += vec3(1.0, 0.95, 0.90) * smoothstep(0.70, 0.98, depth) * down * u_optics.w * clear;

  // Diagonal iOS 26 Glisse bezel shine (1.1dp crisp line fading over opposite corners).
  float shineStrength = u_bezelMeta.x * clear;
  if (shineStrength > 0.005) {
    float toLight = abs(dir.x + dir.y);
    float along = max(-dist, 0.0) / (1.10 * dpr * sqrt(max(1.0, toLight)));
    if (along < 1.0) {
      float s = shineStrength * pow(max(min(1.0, toLight), 0.0001), 1.5) * (1.0 - pow(max(along, 0.0001), 1.5));
      glass = mix(glass, vec3(1.0), s);
    }
  }

  frag_color = vec4(clamp(glass, 0.0, 1.0), 1.0);
}
