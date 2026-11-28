#version 460 core
#include <flutter/runtime_effect.glsl>

// Used through ImageFilter.shader inside a BackdropFilter (Impeller only).
// uSize (floats 0,1) and uTex (sampler 0) are filled in by the engine.
uniform vec2 uSize;
uniform sampler2D uTex;

uniform float uRadius;      // corner radius, px
uniform float uRefraction;  // 0..1.2
uniform float uBezel;       // px, width of the lens rim
uniform float uDispersion;  // 0..1
uniform float uSpecular;    // 0..1.5
uniform float uLight;       // radians, light direction
uniform float uBlur;        // px
uniform float uTintR;
uniform float uTintG;
uniform float uTintB;
uniform float uTintA;
uniform float uSat;
uniform float uTime;
uniform float uFlow;        // 0..1 animated distortion
uniform float uTouchX;
uniform float uTouchY;
uniform float uTouchAmt;    // 0..1 press amount
uniform float uUltra;       // 1.0 = dispersion + extra taps
uniform float uDpr;
uniform float uCurve;       // 0..1 lens profile: 0 soft bevel, 1 steep convex
uniform float uShade;       // 0..1 inner depth shading + sheen
uniform float uMagnify;     // 0..1 magnification of the flat centre

out vec4 fragColor;

float sdRoundBox(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + vec2(r);
  return min(max(q.x, q.y), 0.0) + length(max(q, vec2(0.0))) - r;
}

vec4 backdrop(vec2 pix) {
  vec2 uv = clamp(pix, vec2(0.5), uSize - vec2(0.5)) / uSize;
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(uTex, uv);
}

float ign(vec2 p) {
  return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

vec3 blurAt(vec2 pix, float rad, float rot) {
  vec3 acc = backdrop(pix).rgb;
  if (rad < 0.75) {
    return acc;
  }
  float tot = 1.0;
  for (int i = 0; i < 12; i++) {
    float fi = float(i);
    float rr = sqrt((fi + 0.5) / 12.0) * rad;
    float a = fi * 2.399963 + rot;
    acc += backdrop(pix + vec2(cos(a), sin(a)) * rr).rgb;
    tot += 1.0;
  }
  return acc / tot;
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 hs = uSize * 0.5;
  vec2 p = frag - hs;
  float r = min(uRadius, min(hs.x, hs.y));
  float sd = sdRoundBox(p, hs, r);
  float depth = max(-sd, 0.0);

  // surface normal (outward) by central differences
  vec2 g = vec2(
    sdRoundBox(p + vec2(1.0, 0.0), hs, r) - sdRoundBox(p - vec2(1.0, 0.0), hs, r),
    sdRoundBox(p + vec2(0.0, 1.0), hs, r) - sdRoundBox(p - vec2(0.0, 1.0), hs, r)
  );
  vec2 n = g / max(length(g), 0.0001);

  float bez = max(uBezel, 1.0);
  float t = clamp(1.0 - depth / bez, 0.0, 1.0);        // 1 at the edge, 0 inside the rim
  // convex lens profile: slope grows towards the rim, steeper with uCurve
  float pw = mix(3.2, 1.15, clamp(uCurve, 0.0, 1.0));
  float slope = pow(t, pw);
  float cap = sqrt(max(1.0 - (1.0 - t) * (1.0 - t), 0.0));   // circular bezel, steep at the very edge
  float bend = mix(slope, cap, 0.35 * uCurve);
  float disp = uRefraction * bez * 1.9 * bend;

  // sample position: rays bend so the rim shows content from further inside
  vec2 sp = p - n * disp * step(0.0001, t);
  sp = sp * (1.0 - (0.02 * uRefraction + 0.10 * uMagnify) * (1.0 - t));   // centre magnification

  // animated flow distortion
  if (uFlow > 0.001) {
    vec2 w = vec2(
      sin(frag.y * 0.018 + uTime * 0.9) + sin(frag.y * 0.043 - uTime * 0.6),
      cos(frag.x * 0.021 - uTime * 0.7) + cos(frag.x * 0.037 + uTime * 0.5)
    );
    sp += w * uFlow * 2.2 * uDpr;
  }

  // touch lens: magnify around the finger
  if (uTouchAmt > 0.001) {
    vec2 tp = vec2(uTouchX, uTouchY) - hs;
    float fall = exp(-dot(p - tp, p - tp) / (2.0 * 60.0 * 60.0 * uDpr * uDpr));
    sp = tp + (sp - tp) * (1.0 - 0.22 * uTouchAmt * fall);
  }

  float rot = ign(frag) * 6.2831853;
  vec2 base = hs + sp;
  vec3 col;
  if (uDispersion > 0.01 && t > 0.01) {
    // red and blue bend by different amounts along the surface normal
    vec2 dir = -n * uDispersion * 0.30 * bez * pow(t, 1.4);
    if (uUltra > 0.5) {
      col.r = blurAt(base + dir, uBlur, rot).r;
      col.g = blurAt(base, uBlur, rot).g;
      col.b = blurAt(base - dir, uBlur, rot).b;
    } else {
      col.r = backdrop(base + dir).r;
      col.g = blurAt(base, uBlur, rot).g;
      col.b = backdrop(base - dir).b;
    }
  } else {
    col = blurAt(base, uBlur, rot);
  }

  // saturation + tint
  float lum = dot(col, vec3(0.299, 0.587, 0.114));
  col = mix(vec3(lum), col, uSat * 1.12);
  col = (col - 0.5) * 1.06 + 0.5 + 0.02;               // vibrancy: a touch of contrast and lift
  col = mix(col, vec3(uTintR, uTintG, uTintB), uTintA);

  // specular rim: a lit edge facing the light, a dimmer one opposite
  vec2 L = vec2(cos(uLight), -sin(uLight));
  float facing = dot(n, L);
  float rim = exp(-depth / (1.4 * uDpr));
  float wide = exp(-depth / (bez * 0.55));
  float s1 = pow(max(facing, 0.0), 2.2);
  float s2 = pow(max(-facing, 0.0), 3.0) * 0.5;
  float spec = (s1 + s2) * (rim * 1.05 + wide * 0.2) * uSpecular;
  col += vec3(spec);
  col += vec3(0.09) * rim * uSpecular;                 // fresnel hairline all around

  // inner depth: shadowed far side, glowing lit side, soft top sheen
  float deep = exp(-depth / (bez * 1.3));
  col *= 1.0 - uShade * 0.22 * deep * max(-facing * 0.5 + 0.5, 0.0) * 0.8;
  col += vec3(uShade * 0.10) * wide * max(facing, 0.0);
  float vy = clamp((p.y + hs.y) / max(uSize.y, 1.0), 0.0, 1.0);
  col += vec3(uShade * 0.045) * (1.0 - vy) * (1.0 - vy);
  float diag = (p.x / max(uSize.x, 1.0)) * 0.6 + vy;
  col += vec3(uShade * 0.05) * smoothstep(0.05, 0.0, abs(diag - 0.45)); // soft glossy streak
  col += vec3(0.05) * uTouchAmt;                       // press glow

  fragColor = vec4(clamp(col, vec3(0.0), vec3(1.0)), 1.0);
}
