#version 330
#extension GL_ARB_separate_shader_objects : require
// Minecraft 26.4 Globals layout. Kept inline so the runtime compiler sees plain GLSL.
layout(std140) uniform Globals {
    ivec3 CameraBlockPos;
    float GlintAlpha;
    vec3 CameraOffset;
    float GameTime;
    vec2 ScreenSize;
    int MenuBlurRadius;
    int UseRgss;
};
uniform sampler2D InSampler;
layout(std140) uniform HitFeedback { vec4 Pulse; };
layout(location = 0) in vec2 texCoord;
layout(location = 0) out vec4 fragColor;
void main() {
    // GameTime includes the render partial tick: the return is smooth at display FPS.
    float age = mod(GameTime * 24000.0 - Pulse.x + 20.0, 20.0);
    float t = clamp(age / Pulse.z, 0.0, 1.0);
    float envelope = 1.0 - t * t * (3.0 - 2.0 * t);
    float zoom = 1.0 + Pulse.y * envelope;
    vec2 uv = vec2(0.5) + (texCoord - vec2(0.5)) / zoom;
    fragColor = texture(InSampler, uv);
}

