#include <flutter/runtime_effect.glsl>
uniform vec2 size;
uniform vec4 crop;
uniform float progress;
uniform sampler2D art;
out vec4 fragColor;

float grain(vec2 p) { return fract(sin(dot(p, vec2(41.37, 53.19))) * 14512.17); }

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3. - 2. * f);
  return mix(mix(grain(i), grain(i + vec2(1., 0.)), f.x),
             mix(grain(i + vec2(0., 1.)), grain(i + vec2(1., 1.)), f.x), f.y);
}

void main() {
  vec2 uv = FlutterFragCoord().xy / size;
  vec4 source = texture(art, crop.xy + uv * crop.zw);
  float pattern = .48 * noise(uv * 7.) + .19 * noise(uv * 25.) + .33 * (1. - uv.y);
  float remaining = pattern - mix(-.09, 1.04, progress);
  float alpha = smoothstep(-.01, .01, remaining);
  vec3 flame = mix(vec3(1., .24, .03), vec3(1., .86, .36), smoothstep(.0, .04, remaining));
  vec3 color = mix(flame * source.a, source.rgb, smoothstep(.025, .095, remaining));
  fragColor = vec4(color, source.a) * alpha;
}
