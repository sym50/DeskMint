#version 320 es
// Copyright (c) DeskMint contributors. Licensed under the MIT License.
//
// Original single-shape, loop-free optical Liquid Glass fragment shader for
// Flutter ImageFilter.shader (Windows Direct3D 11 / ANGLE Impeller, Vulkan,
// Metal, and SkSL). Uses strictly unrolled constant-count taps and zero array
// uniforms so both `impellerc --sksl` and Microsoft `d3dcompiler_47.dll`
// compile cleanly with zero warnings and zero runtime crashes.

#include <flutter/runtime_effect.glsl>

precision highp float;

// Engine-bound uniforms for ImageFilter.shader:
//   Float indices 0..1: bound backdrop texture size in physical pixels.
uniform vec2 u_size;
//   Sampler index 0: bound backdrop texture.
uniform sampler2D u_texture;

// User-bound float uniforms (indices 2..13):
//   Index 2: widget aspect ratio (width / height); falls back to u_size ratio if <= 0.
uniform float u_aspect;
//   Index 3: normalized corner radius relative to half min-extent (0..1; 1 = pill/circle).
uniform float u_radius_norm;
//   Index 4: rim bevel refraction strength (0.0..0.35).
uniform float u_refract;
//   Index 5: RGB chromatic dispersion offset in physical pixels (0.0..4.0).
uniform float u_dispersion;
//   Index 6: frosted micro-blur radius in physical pixels (0.0..8.0).
uniform float u_blur_px;
//   Indices 7..10: glass readability tint RGBA.
uniform float u_tint_r;
uniform float u_tint_g;
uniform float u_tint_b;
uniform float u_tint_a;
//   Index 11: theme flag (1.0 = dark, 0.0 = light).
uniform float u_dark;
//   Index 12: interactive highlight surge (0.0..1.0).
uniform float u_highlight;
//   Index 13: corner shape blend (0.0 = rounded rect/pill/circle, 1.0 = squircle).
uniform float u_squircle;

out vec4 frag_color;

float sdRoundedShape(vec2 p, vec2 b, float r, float squircleMix) {
  vec2 q = abs(p) - b + vec2(r);
  vec2 mq = max(q, vec2(0.0));
  float l2 = length(mq);
  // Strictly positive base avoids pow(0, y) NaN on D3D11/HLSL drivers.
  vec2 mqSafe = max(mq, vec2(1e-5));
  float lp = pow(pow(mqSafe.x, 2.6) + pow(mqSafe.y, 2.6), 0.38461538);
  float cornerDist = mix(l2, lp, squircleMix);
  return min(max(q.x, q.y), 0.0) + cornerDist - r;
}

vec2 clampUV(vec2 uv) {
  return clamp(uv, vec2(0.002), vec2(0.998));
}

// Fixed 9-tap unrolled concentric Gaussian-weighted frosted sampler.
// Completely branchless and loop-free for clean HLSL/D3D11 compilation.
vec3 sampleFrosted9(vec2 c, vec2 r) {
  vec2 rIn = r * 0.48;
  vec3 sum = texture(u_texture, clampUV(c)).rgb * 0.24;
  sum += texture(u_texture, clampUV(c + vec2( rIn.x,  rIn.y))).rgb * 0.11;
  sum += texture(u_texture, clampUV(c + vec2(-rIn.x,  rIn.y))).rgb * 0.11;
  sum += texture(u_texture, clampUV(c + vec2( rIn.x, -rIn.y))).rgb * 0.11;
  sum += texture(u_texture, clampUV(c + vec2(-rIn.x, -rIn.y))).rgb * 0.11;
  sum += texture(u_texture, clampUV(c + vec2( r.x,  0.0))).rgb * 0.08;
  sum += texture(u_texture, clampUV(c + vec2(-r.x,  0.0))).rgb * 0.08;
  sum += texture(u_texture, clampUV(c + vec2( 0.0,  r.y))).rgb * 0.08;
  sum += texture(u_texture, clampUV(c + vec2( 0.0, -r.y))).rgb * 0.08;
  return sum;
}

void main() {
  vec2 texSize = max(u_size, vec2(1.0));
  // Flutter 3.50+ ImageFilter.shader aligns FlutterFragCoord directly with
  // u_texture on Windows Impeller (matching stretch_effect.frag) -- NEVER flip Y.
  vec2 uv = FlutterFragCoord().xy / texSize;

  float aspect = u_aspect > 0.001 ? u_aspect : (texSize.x / texSize.y);
  vec2 halfExt = aspect >= 1.0
      ? vec2(aspect, 1.0)
      : vec2(1.0, 1.0 / max(aspect, 0.001));
  vec2 p = (uv * 2.0 - 1.0) * halfExt;

  float cornerR = clamp(u_radius_norm, 0.0, 1.0);
  float squircleMix = clamp(u_squircle, 0.0, 1.0);

  float d = sdRoundedShape(p, halfExt, cornerR, squircleMix);
  float distIn = max(-d, 0.0);

  // Smooth outward normal from 4-point central difference of the single-shape SDF.
  float eps = 0.015;
  float dx = sdRoundedShape(p + vec2(eps, 0.0), halfExt, cornerR, squircleMix) -
             sdRoundedShape(p - vec2(eps, 0.0), halfExt, cornerR, squircleMix);
  float dy = sdRoundedShape(p + vec2(0.0, eps), halfExt, cornerR, squircleMix) -
             sdRoundedShape(p - vec2(0.0, eps), halfExt, cornerR, squircleMix);
  vec2 grad = vec2(dx, dy);
  float gradLen = length(grad);
  vec2 n = gradLen > 1e-4 ? (grad / gradLen) : vec2(0.0, -1.0);

  // Curved outer bevel profile: strong optical lens bending near the glass rim,
  // flat distortion-free interior so foreground text and icons stay razor-sharp.
  float bevelT = clamp(distIn / 0.42, 0.0, 1.0);
  float invT = 1.0 - bevelT;
  float slope = invT * invT * (1.0 + 0.35 * invT);

  // Inward Snell-style bevel refraction converted cleanly to normalized UV.
  vec2 refractUV = (-n * (slope * u_refract)) / (2.0 * halfExt);
  vec2 sampleUV = uv + refractUV;

  // Unrolled 9-tap frosted sample around the refracted coordinate.
  vec2 blurStep = vec2(max(u_blur_px, 0.0)) / texSize;
  vec3 col = sampleFrosted9(sampleUV, blurStep);

  // Unconditional (branchless) prismatic RGB chromatic dispersion along rim normal.
  vec2 dispUV = (-n * (slope * u_dispersion)) / texSize;
  float rShift = texture(u_texture, clampUV(sampleUV + dispUV)).r;
  float bShift = texture(u_texture, clampUV(sampleUV - dispUV * 0.55)).b;
  float dispActive = clamp(u_dispersion * 10.0, 0.0, 1.0);
  float caMix = clamp(slope * 0.65, 0.0, 0.72) * dispActive;
  col.r = mix(col.r, rShift, caMix);
  col.b = mix(col.b, bShift, caMix);

  // Subtle optical vibrancy lift (preserves natural wallpaper tones).
  float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
  float sat = mix(1.05, 1.20, clamp(u_refract * 4.2, 0.0, 1.0));
  col = mix(vec3(luma), col, sat);

  // Balanced glass readability tint veil.
  vec3 tint = vec3(u_tint_r, u_tint_g, u_tint_b);
  col = mix(col, tint, clamp(u_tint_a, 0.0, 1.0));

  // Crisp Fresnel specular rim highlight + gentle overhead caustic sheen.
  vec2 keyDir = normalize(vec2(-0.58, -0.81));
  vec2 bounceDir = normalize(vec2(0.60, 0.80));
  float keyDot = max(dot(n, keyDir), 0.0);
  float bounceDot = max(dot(n, bounceDir), 0.0);
  float keySpec = keyDot * keyDot;
  float bounceSpec = bounceDot * bounceDot;

  float razorEdge = exp(-distIn * 14.0);
  float bevelSheen = slope * 0.18;
  float fresnel = (keySpec * 0.72 + bounceSpec * 0.34 + 0.10) *
                  (razorEdge * 0.76 + bevelSheen);

  float localY = clamp(uv.y, 0.0, 1.0);
  float topInv = 1.0 - localY;
  float caustic = smoothstep(0.46, 0.0, localY) *
                  (topInv * topInv) *
                  (u_dark > 0.5 ? 0.06 : 0.14);

  float boost = 1.0 + clamp(u_highlight, 0.0, 1.0) * 0.50;
  float themeGain = u_dark > 0.5 ? 0.30 : 0.44;
  col += vec3((fresnel * themeGain + caustic) * boost);

  frag_color = vec4(clamp(col, 0.0, 1.0), 1.0);
}
