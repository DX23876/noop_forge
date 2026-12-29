// The motion in a photographed place: water runs and leaves sway, by the marks in the place's motion.png (red water, green the way it
// runs, blue sway). Android draws the same lines in `ThemePhotoScene`; change both together.
#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

[[ stitchable ]] half4 photoPlace(float2 at, SwiftUI::Layer layer, float2 size, float time, texture2d<half> marks) {
  constexpr sampler lin(filter::linear, address::clamp_to_edge);
  float2 whole = float2(marks.get_width(), marks.get_height());
  float s = max(size.x / whole.x, size.y / whole.y);
  float2 uv = float2((at.x - size.x * 0.5) / (whole.x * s) + 0.5, at.y / (whole.y * s));
  float3 m = float3(marks.sample(lin, uv).rgb);
  if (m.r + m.b < 0.004) { return layer.sample(at); }
  // Leaves and grass: a slow gust that wanders to the right, and a quick flutter in it.
  float gust = 0.5 + 0.5 * sin(at.x * 0.013 + at.y * 0.005 - time * 1.25);
  float sway = m.b * ((0.4 + gust) * (1.6 * sin(time * 1.9 - at.y * 0.021 + at.x * 0.017) + 0.5 * sin(time * 3.9 + at.x * 0.19 - at.y * 0.11)));
  half4 still = layer.sample(at - float2(sway, 0.0));
  if (m.r < 0.004) { return still; }
  // Water: two copies take turns drifting with the current, so that neither is ever drawn far; all of it trembles.
  float near = clamp((uv.y - 0.5) * 2.0, 0.0, 1.0);
  float turn = (m.g - 0.5) * 6.2831853;
  float2 way = float2(cos(turn), sin(turn)) * (2.0 + 7.0 * near);
  // Nearer and farther water take their turns at other moments, or all of it would grow soft and sharp together. To the
  // side the moment hardly changes, for that would bend the waves.
  float lag = 0.5 + 0.42 * sin(at.y * 0.037 + at.x * 0.004) + 0.12 * sin(at.y * 0.013 - at.x * 0.009);
  float a = fract(time / 1.8 + lag), b = fract(time / 1.8 + lag + 0.5);
  float shake = (0.2 + 1.1 * near) * (0.6 * sin(at.y * (1.5 - 1.1 * near) - time * 2.1) + 0.5 * sin(at.y * 0.35 + at.x * 0.02 - time * 1.4));
  half4 one = layer.sample(at + float2(shake, 0.0) - way * (a - 0.5) * 1.8);
  half4 two = layer.sample(at + float2(shake, 0.0) - way * (b - 0.5) * 1.8);
  return mix(still, mix(two, one, half(smoothstep(0.2, 0.8, 1.0 - abs(2.0 * a - 1.0)))), half(m.r));
}
