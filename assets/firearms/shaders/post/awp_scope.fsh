#version 330
#extension GL_ARB_separate_shader_objects : require
uniform sampler2D InSampler;
uniform sampler2D MaskSampler;
uniform sampler2D LensSampler;
uniform sampler2D LineSampler;
layout(std140) uniform SamplerInfo {
    vec2 OutSize;
    vec2 InSize;
    vec2 MaskSize;
    vec2 LensSize;
    vec2 LineSize;
};
layout(location = 0) in vec2 texCoord;
layout(location = 0) out vec4 fragColor;
// Mitchell-Netravali reconstruction balances edge smoothness and detail.
float mitchell(float x) {
    x = abs(x);
    if (x < 1.0) return ((7.0 * x - 12.0) * x * x + 16.0 / 3.0) / 6.0;
    if (x < 2.0) return (((-7.0 / 3.0 * x + 12.0) * x - 20.0) * x + 32.0 / 3.0) / 6.0;
    return 0.0;
}
vec3 magnifyScene(vec2 uv) {
    vec2 position = uv * InSize - 0.5;
    vec2 base = floor(position);
    vec2 fraction = position - base;
    vec3 color = vec3(0.0);
    vec3 localMin = vec3(1.0);
    vec3 localMax = vec3(0.0);
    for (int y = -1; y <= 2; ++y) {
        for (int x = -1; x <= 2; ++x) {
            vec2 samplePixel = clamp(base + vec2(x, y), vec2(0.0), InSize - 1.0);
            vec3 sampleColor = texture(InSampler, (samplePixel + 0.5) / InSize).rgb;
            color += sampleColor * mitchell(float(x) - fraction.x) * mitchell(float(y) - fraction.y);
            if (x >= 0 && x <= 1 && y >= 0 && y <= 1) {
                localMin = min(localMin, sampleColor);
                localMax = max(localMax, sampleColor);
            }
        }
    }
    // Clamp negative filter lobes to avoid bright halos along silhouettes.
    return clamp(color, localMin, localMax);
}
void main() {
    vec2 pixel = (texCoord - 0.5) * OutSize;
    vec2 scopeUV = pixel / (min(OutSize.x, OutSize.y) * 0.96) + 0.5;
    if (any(lessThan(scopeUV, vec2(0.0))) || any(greaterThan(scopeUV, vec2(1.0)))) {
        fragColor = vec4(0.0, 0.0, 0.0, 1.0);
        return;
    }
    vec3 scene = magnifyScene(0.5 + (texCoord - 0.5) / 2.5);
    vec4 lens = texture(LensSampler, scopeUV);
    scene = mix(scene, lens.rgb, lens.a * 0.045);
    float vertical = texture(LineSampler, vec2(clamp(pixel.x / 5.0 + 0.5, 0.0, 1.0), 0.5)).a;
    float horizontal = texture(LineSampler, vec2(clamp(pixel.y / 5.0 + 0.5, 0.0, 1.0), 0.5)).a;
    scene *= 1.0 - max(vertical, horizontal);
    float mask = texture(MaskSampler, scopeUV).a;
    fragColor = vec4(scene * (1.0 - mask), 1.0);
}
