#include <flutter/runtime_effect.glsl>
uniform vec2 size;
uniform vec4 crop;
uniform float ink;
uniform float vignette;
uniform sampler2D art;
out vec4 fragColor;

void main() {
  vec2 uv = FlutterFragCoord().xy / size;
  vec4 source = texture(art, crop.xy + uv * crop.zw);
  float light = dot(source.rgb, vec3(0.25, 0.64, 0.11));
  float halftone = (sin(uv.x * size.x * 2.8) * sin(uv.y * size.y * 2.8)) * .026;
  float levels = floor(clamp(light + halftone, 0.0, 1.0) * 6.0 + .5) / 6.0;
  vec3 printColor = mix(vec3(.036, .137, .157), vec3(1., .835, .55), levels);
  vec2 edge = (uv - .5) * 1.4142;
  float shade = 1. - vignette * smoothstep(.13, 1., dot(edge, edge));
  fragColor = vec4(mix(source.rgb, printColor * source.a, ink) * shade, source.a);
}
