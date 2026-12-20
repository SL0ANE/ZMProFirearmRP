layout(location=13) flat in mat3 faSmokePoly0;
layout(location=16) flat in mat3 faSmokePoly1;
layout(location=19) flat in mat3 faSmokePoly2;
layout(location=7) in vec3 faSmokeRay;
layout(location=8) flat in vec3 faSmokeCenter;
layout(location=9) flat in vec3 faSmokeParams;
layout(location=10) flat in uint faSmokeNeighbors;
layout(location=11) flat in vec3 faSmokeTint;
layout(location=12) flat in ivec2 faSmokeNoiseOrigin;

// Downsampled installed CS2 Worley-Perlin volume, in a shared item-atlas region.
vec4 faSmokeNoiseCorners(ivec3 p) {
    p = p & ivec3(63);
    ivec2 tile = ivec2(p.z & 7, p.z >> 3)*64;
    vec4 c = texelFetch(Sampler0, faSmokeNoiseOrigin + tile + p.xy, 0);
    c.a = clamp((c.a*255.0-1.0)/253.0, 0.0, 1.0);
    return c;
}
float faSmokeVolumeNoise(vec3 p) {
    vec3 q = fract(p)*64.0;
    ivec3 i = ivec3(floor(q));
    vec3 t = fract(q);
    vec4 a = faSmokeNoiseCorners(i), b = faSmokeNoiseCorners(i+ivec3(0,0,1));
    float lo = mix(mix(a.r,a.g,t.x),mix(a.b,a.a,t.x),t.y);
    float hi = mix(mix(b.r,b.g,t.x),mix(b.b,b.a,t.x),t.y);
    return sqrt(clamp(mix(lo,hi,t.z)*3.5,0.0,1.0));
}
// Binary samples live at logical voxel centers, shared by adjacent cells.
// Each octant evaluates the same eight-corner trilinear field used to define
// a Marching Cubes isosurface. Sample that same field on intersecting sheets.
float faSmokeOccupied(ivec3 offset) {
    if (all(equal(offset, ivec3(0)))) return 1.0;
    int i = (offset.z+1)*9 + (offset.y+1)*3 + offset.x+1;
    if (i > 13) --i;
    return float((faSmokeNeighbors >> uint(i)) & 1u);
}
float faSmokeBoundary(vec3 p) {
    // Fully surrounded cells have an exactly constant scalar field.
    if (faSmokeNeighbors == 0x03ffffffu) return 1.0;
    ivec3 side = ivec3(mix(vec3(-1.0), vec3(1.0), greaterThanEqual(p, vec3(0.0))));
    vec3 f = abs(p);
    float c000 = 1.0;
    float c100 = faSmokeOccupied(ivec3(side.x,0,0));
    float c010 = faSmokeOccupied(ivec3(0,side.y,0));
    float c110 = faSmokeOccupied(ivec3(side.xy,0));
    float c001 = faSmokeOccupied(ivec3(0,0,side.z));
    float c101 = faSmokeOccupied(ivec3(side.x,0,side.z));
    float c011 = faSmokeOccupied(ivec3(0,side.yz));
    float c111 = faSmokeOccupied(side);
    float field = mix(mix(mix(c000,c100,f.x), mix(c010,c110,f.x), f.y),
                      mix(mix(c001,c101,f.x), mix(c011,c111,f.x), f.y), f.z);
    // Exact same quadratic field, evaluated from vertex-prepared coefficients.
    vec3 px=vec3(1.0,p.x,p.x*p.x),py=vec3(1.0,p.y,p.y*p.y);
    mat3 plane=faSmokePoly0+p.z*(faSmokePoly1+p.z*faSmokePoly2);
    float rounded=dot(px,plane*py);
    return mix(field,rounded,0.45);
}
// Preserve narrow face-connected bridges without smoothing the outer noise.
// Links come from dense neighbors, so cleared cells do not receive bridges.
float faSmokeConnectionCore(vec3 p) {
    vec3 positive = vec3(faSmokeOccupied(ivec3(1,0,0)),
                         faSmokeOccupied(ivec3(0,1,0)),
                         faSmokeOccupied(ivec3(0,0,1)));
    vec3 negative = vec3(faSmokeOccupied(ivec3(-1,0,0)),
                         faSmokeOccupied(ivec3(0,-1,0)),
                         faSmokeOccupied(ivec3(0,0,-1)));
    vec3 links = max(positive*smoothstep(vec3(-0.20),vec3(0.0),p),
                     negative*(1.0-smoothstep(vec3(0.0),vec3(0.20),p)));
    vec3 radius2 = vec3(dot(p.yz,p.yz),dot(p.xz,p.xz),dot(p.xy,p.xy));
    vec3 core = links*(1.0-smoothstep(vec3(0.01),vec3(0.0576),radius2));
    return max(core.x,max(core.y,core.z));
}
// Independent screen-space coverage for each world-space voxel and plane.
// XORing a Bayer rank only permutes its bits: at 50% opacity that leaves
// just two possible masks. Hash the full pixel/layer pair instead, allowing
// stacked cards to cover each other's holes. No time-dependent seed.
uint faSmokeDitherHash(uint value) {
    value ^= value >> 16u;
    value *= 0x7feb352du;
    value ^= value >> 15u;
    value *= 0x846ca68bu;
    value ^= value >> 16u;
    return value;
}
float faSmokeDither(int plane) {
    ivec3 cell = CameraBlockPos + ivec3(floor(faSmokeCenter-CameraOffset));
    uint seed = uint(cell.x)*73856093u ^ uint(cell.y)*19349663u
              ^ uint(cell.z)*83492791u ^ uint(plane)*2654435761u;
    seed = faSmokeDitherHash(seed);
    uvec2 pixel = uvec2(ivec2(gl_FragCoord.xy));
    // World-cell seed offsets the pixel hash separately for every layer.
    uint rank = faSmokeDitherHash((pixel.x+seed)*0x9e3779b9u
                                ^ pixel.y*0x85ebca6bu ^ (seed >> 1u));
    return (float(rank >> 8u)+0.5)/16777216.0;
}
// One density evaluation on the rasterized sheet, not a raymarch.
vec4 faCrossSmoke() {
    if (faSmokeParams.x < 0.003) discard;
    vec3 direction = normalize(faSmokeRay);
    // YZ, XY, XZ card normals. Fade coverage at grazing angles like foliage,
    // not lighting or RGB: surviving samples keep their actual local light.
    vec3 projected = abs(direction.xzy);
    int plane = int(faSmokeParams.y+0.5);
    // Hidden within 5.7 degrees of edge-on; fully present above 30 degrees.
    // At least one axis stays fully present: max(abs(view)) >= 1/sqrt(3).
    vec3 viewWeights = smoothstep(vec3(0.10),vec3(0.50),projected);
    float viewFade = viewWeights[plane];
    float dither = faSmokeDither(plane);
    // Reuse the final threshold, without another mask or a temporal seed.
    // Rejected grazing samples skip all field and noise calculations.
    if (viewFade <= dither) discard;
    float projectedArea = max(dot(projected,viewWeights),0.0001);
    float share = 1.0/projectedArea;
    vec3 local = faSmokeRay-faSmokeCenter;
    float field = faSmokeBoundary(local);
    if (field <= 0.5) discard;
    vec3 world = vec3(CameraBlockPos % ivec3(128)) + faSmokeRay - CameraOffset;
    vec3 broadFlow = fract(GameTime * vec3(-43.0, -108.0, 20.0));
    vec3 fineFlow = fract(GameTime * vec3(63.0, -168.0, -42.0));
    vec3 curlPhase = GameTime * 6.28318530718 * vec3(120.0,168.0,96.0);
    float strength = smoothstep(0.0,1.0,faSmokeParams.x);
    float volume = clamp((field-0.5)*2.0,0.0,1.0);
    if (volume-(1.0-strength)*0.62 <= 0.015) discard;
    float detailDistance = 1.0-smoothstep(10.0,24.0,length(faSmokeRay));
    float detailWeight = detailDistance*(1.0-smoothstep(0.55,0.95,volume));
    float shape = faSmokeVolumeNoise(world*0.30+broadFlow);
    float detail = 0.5;
    if (detailWeight > 0.01) {
        vec3 curl = 0.11*sin(world.yzx*1.7+curlPhase+vec3(0.0,2.1,4.2));
        detail = faSmokeVolumeNoise((world+curl)*0.70+fineFlow+vec3(shape*0.07));
    }
    float erosion = 0.50*shape+0.50*mix(0.5,detail,detailWeight)*(1.0-0.30*volume);
    float filaments = max(0.0,volume-erosion*(1.0-0.35*volume)-(1.0-strength)*0.62);
    float connectionFloor = 0.14-(1.0-strength)*0.62;
    if (filaments < connectionFloor)
        filaments = max(filaments,faSmokeConnectionCore(local)*connectionFloor);
    float boundary = smoothstep(0.015,0.19,filaments);
    // Neighbor field and noise already soften the outside silhouette.
    // Do not feather tile edges: it opens grid-shaped holes between cells.
    float density = strength*boundary*(0.85+0.6*shape);
    float alpha = (1.0-exp(-density*share*3.6))*viewFade;
    if (alpha <= dither) discard;
    float light = 0.74+0.30*(shape*0.6+detail*0.4);
    return vec4(faSmokeTint*light,1.0);
}
