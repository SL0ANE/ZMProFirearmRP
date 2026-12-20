#version 330
#extension GL_ARB_separate_shader_objects : require

#include <minecraft:projection.glsl>
#include <minecraft:globals.glsl>
#include <minecraft:dynamictransforms.glsl>
#include <minecraft:light.glsl>
#include <minecraft:fog.glsl>
#include <minecraft:sample_lightmap.glsl>

// Item vertex layout, Java 26.4
layout(location=0) in vec3 Position;
layout(location=1) in vec4 Color;
layout(location=2) in vec2 UV0;
layout(location=3) in ivec2 UV1;
layout(location=4) in ivec2 UV2;
layout(location=6) in vec3 Normal;

layout(location=2) out vec4 vertexColor;
layout(location=5) out vec2 texCoord0;
#ifdef GLINT_SPECIAL
layout(location=5) in vec2 UV3;
#endif
#ifdef GLINT
layout(location=6) out vec2 texCoordGlint;
#endif
#ifndef OIT_ALPHA_ONLY
uniform sampler2D Sampler1;
uniform sampler2D Sampler2;
layout(location=0) out float sphericalVertexDistance;
layout(location=1) out float cylindricalVertexDistance;
layout(location=3) out vec4 lightMapColor;
layout(location=4) out vec4 overlayColor;
#endif

// Only flash faces carry the constant tint #FDF9FB together with emission 15.
bool isFlashPlane() {
	ivec3 tint = ivec3(Color.rgb * 255.0 + 0.5);
	return tint == ivec3(253, 249, 251) && UV2 == ivec2(240);
}

#include <firearms:smoke_vertex.glsl>

void main() {
	gl_Position = ProjMat * ModelViewMat * vec4(Position, 1.0);
	texCoord0 = UV0;
	bool emissive = isFlashPlane();
	if (emissive) {
		vertexColor = vec4(1.0, 1.0, 1.0, Color.a);
	} else {
		vertexColor = minecraft_mix_light(Light0_Direction, Light1_Direction, Normal, Color);
	}

#ifndef OIT_ALPHA_ONLY
	overlayColor = texelFetch(Sampler1, UV1, 0);
	lightMapColor = emissive ? vec4(1.0) : sample_lightmap(Sampler2, UV2);
	cylindricalVertexDistance = fog_cylindrical_distance(Position);
	sphericalVertexDistance = fog_spherical_distance(Position);
#endif

#ifdef GLINT
#ifdef GLINT_SPECIAL
	vec2 glintUV = UV3;
#else
	vec2 glintUV = UV0;
#endif
	texCoordGlint = (TextureMat * vec4(glintUV, 0.0, 1.0)).xy;
#endif
	faSmokeVertex();
#ifndef OIT_ALPHA_ONLY
	if (faSmokeParams.z > 0.5) {
		// Keep the actual local UV2 light sample. Only correct fog coordinates
		// after expanding the metadata carrier into the three physical cards.
		cylindricalVertexDistance = fog_cylindrical_distance(faSmokeRay);
		sphericalVertexDistance = fog_spherical_distance(faSmokeRay);
	}
#endif
}
