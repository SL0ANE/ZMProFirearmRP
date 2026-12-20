// One grid-aligned 1 m voxel. The authored corners are slightly inset so
// every vertex can recover the same cell without a per-instance uniform.
// Cross-card renderer: metadata carrier stays compatible with existing entities.
layout(location=7) out vec3 faSmokeRay;
layout(location=8) flat out vec3 faSmokeCenter;
layout(location=9) flat out vec3 faSmokeParams;
layout(location=10) flat out uint faSmokeNeighbors;
uniform sampler2D Sampler0;
layout(location=11) flat out vec3 faSmokeTint;
layout(location=12) flat out ivec2 faSmokeNoiseOrigin;

layout(location=13) flat out mat3 faSmokePoly0;
layout(location=16) flat out mat3 faSmokePoly1;
layout(location=19) flat out mat3 faSmokePoly2;

// Convert 27 binary center samples into a shared quadratic B-spline polynomial.
// This is per vertex; no 27-neighbor reconstruction remains in the march loop.
mat3 faSmokeSamplePlane(uint bits, int z) {
    int i=z*9;
    return mat3(
        vec3(float((bits >> uint(i+0)) & 1u),float((bits >> uint(i+1)) & 1u),float((bits >> uint(i+2)) & 1u)),
        vec3(float((bits >> uint(i+3)) & 1u),float((bits >> uint(i+4)) & 1u),float((bits >> uint(i+5)) & 1u)),
        vec3(float((bits >> uint(i+6)) & 1u),float((bits >> uint(i+7)) & 1u),float((bits >> uint(i+8)) & 1u)) );
}
void faSmokePreparePolynomial() {
    uint bits=(faSmokeNeighbors & 8191u) | 8192u | ((faSmokeNeighbors & 0x03ffe000u)<<1);
    const mat3 basis=mat3(vec3(0.125,-0.5,0.5),vec3(0.75,0.0,-1.0),vec3(0.125,0.5,0.5));
    mat3 a=basis*faSmokeSamplePlane(bits,0)*transpose(basis);
    mat3 b=basis*faSmokeSamplePlane(bits,1)*transpose(basis);
    mat3 c=basis*faSmokeSamplePlane(bits,2)*transpose(basis);
    faSmokePoly0=0.125*(a+c)+0.75*b;
    faSmokePoly1=0.5*(c-a);
    faSmokePoly2=0.5*(a+c)-b;
}

void faSmokeVertex() {
    faSmokePoly0=mat3(0.0);
    faSmokePoly1=mat3(0.0);
    faSmokePoly2=mat3(0.0);
    faSmokeRay = vec3(0.0);
    faSmokeCenter = vec3(0.0);
    faSmokeParams = vec3(0.0);
    faSmokeNeighbors = 0u;
    faSmokeTint = vec3(1.0);
    faSmokeNoiseOrigin = ivec2(0);
    if (ProjMat[3][3] != 0.0) return;
    ivec4 marker = ivec4(round(textureLod(Sampler0, UV0, 0.0) * 255.0));
    if (marker.r != 33 || marker.g != 77 || marker.b > 63 || (marker.a < 128 || marker.a > 143)) return;
    vec3 center = floor(Position - CameraOffset) + vec3(0.5) + CameraOffset;
    uvec3 latticeBits = uvec3(clamp(round((abs(Position-center) / 0.499 - 0.5) * vec3(2048.0,4096.0,4096.0)), vec3(0.0), vec3(1023.0,2047.0,2047.0)));
    uvec3 code = latticeBits >> uvec3(2u,3u,3u);
    uint strength = (latticeBits.x & 3u) | ((latticeBits.y & 7u) << 2) | ((latticeBits.z & 7u) << 5);
    faSmokeTint = Color.rgb;
    ivec2 markerPixel = ivec2(floor(UV0 * vec2(textureSize(Sampler0, 0))));
    ivec2 localPixel = ivec2((marker.b & 7)*4 + ((marker.a-128) & 3),
                              512 + (marker.b >> 3)*4 + ((marker.a-128) >> 2));
    faSmokeNoiseOrigin = markerPixel - localPixel;
    faSmokeNeighbors = (code.r << 16) | (code.g << 8) | code.b | (uint(marker.b >> 4) << 24);
    faSmokePreparePolynomial();
    faSmokeParams = vec3(float(strength) / 240.0, 0.0, 1.0);
    faSmokeCenter = center;
    // Three axis-aligned, double-sided cards: YZ (0), XY (1), XZ (2).
    // Exact one-cell bounds: adjacent coplanar tiles share only an edge,
    // never an overlapping area. Opposite windings are culled by the pipeline.
    vec3 s = sign(Position-center);
    vec3 local;
    if (abs(Normal.y) > 0.5) {
        local = vec3(s.x*0.5, 0.0, s.z*0.5);
        faSmokeParams.y = 2.0;
    } else if (abs(Normal.x) > 0.5) {
        local = vec3(0.0, s.y*0.5, s.z*0.5);
        faSmokeParams.y = 0.0;
    } else {
        local = vec3(s.x*0.5, s.y*0.5, 0.0);
        faSmokeParams.y = 1.0;
    }
    faSmokeRay = center + local;
    gl_Position = ProjMat * ModelViewMat * vec4(faSmokeRay, 1.0);
}
