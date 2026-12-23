#include <flutter/runtime_effect.glsl>
uniform vec2 size;
uniform float sweep;
out vec4 fragColor;

void main() {
  vec2 uv = FlutterFragCoord().xy / size;
  float axis = uv.x + .38 * uv.y;
  float delta = abs(axis - (sweep * 1.92 - .27));
  float edge = .22 * (1. - smoothstep(.0, .2, delta));
  float line = .26 * (1. - smoothstep(.0, .029, delta));
  float a = edge + line;
  fragColor = vec4(vec3(1., .88, .56) * a, a);
}
