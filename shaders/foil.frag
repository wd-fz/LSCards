#include <flutter/runtime_effect.glsl>
uniform vec2 size;
uniform sampler2D original;
out vec4 fragColor;

void main() {
  fragColor = texture(original, FlutterFragCoord().xy / size);
}
