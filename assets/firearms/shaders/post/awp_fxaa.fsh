#version 330
#extension GL_ARB_separate_shader_objects : require
uniform sampler2D InSampler;
layout(std140) uniform SamplerInfo {
    vec2 OutSize;
    vec2 InSize;
};
layout(location = 0) in vec2 texCoord;
layout(location = 0) out vec4 fragColor;

float luma(vec3 color) {
    return dot(color, vec3(0.299, 0.587, 0.114));
}
vec3 sampleScene(vec2 uv) {
    vec2 halfPixel = 0.5 / InSize;
    return texture(InSampler, clamp(uv, halfPixel, 1.0 - halfPixel)).rgb;
}
void main() {
    vec2 pixel = 1.0 / InSize;
    vec3 center = sampleScene(texCoord);
    float m = luma(center);
    float nw = luma(sampleScene(texCoord + vec2(-1.0, -1.0) * pixel));
    float ne = luma(sampleScene(texCoord + vec2( 1.0, -1.0) * pixel));
    float sw = luma(sampleScene(texCoord + vec2(-1.0,  1.0) * pixel));
    float se = luma(sampleScene(texCoord + vec2( 1.0,  1.0) * pixel));
    float low = min(m, min(min(nw, ne), min(sw, se)));
    float high = max(m, max(max(nw, ne), max(sw, se)));
    if (high - low < max(0.0312, high * 0.125)) {
        fragColor = vec4(center, 1.0);
        return;
    }
    vec2 direction = vec2(-((nw + ne) - (sw + se)), (nw + sw) - (ne + se));
    float reduce = max((nw + ne + sw + se) * (0.25 / 8.0), 1.0 / 128.0);
    float inverseMinimum = 1.0 / (min(abs(direction.x), abs(direction.y)) + reduce);
    direction = clamp(direction * inverseMinimum, vec2(-8.0), vec2(8.0)) * pixel;
    vec3 narrow = 0.5 * (sampleScene(texCoord - direction / 6.0) + sampleScene(texCoord + direction / 6.0));
    vec3 wide = narrow * 0.5 + 0.25 * (sampleScene(texCoord - direction * 0.5) + sampleScene(texCoord + direction * 0.5));
    float wideLuma = luma(wide);
    fragColor = vec4((wideLuma < low || wideLuma > high) ? narrow : wide, 1.0);
}
