/*
================================================================================
 Voxy LOD patch -- TRANSLUCENT pass  (SEUS Renewed E2 water/ice/glass)
================================================================================
 Outputs to E2 Overworld's gbuffers_water.fsh layout (DRAWBUFFERS:034):
   colortex0 (gcolor)    = vec4(0.0, 0.0, 0.0, 0.15)  [blended via voxy.json]
   colortex3 (composite) = OutputGBufferDataTransparent target0 [blending off]
   colortex4 (gaux1)     = OutputGBufferDataTransparent target1 [blending off]
 Note: colortex1 (gdepth) and colortex2 (gnormal) are NOT written so the ocean
 floor's terrain data and baked skylight survive for WaterFog / Caustics.
================================================================================
*/

layout(location = 0) out vec4 voxyColortex0;
layout(location = 1) out vec4 voxyColortex3;
layout(location = 2) out vec4 voxyColortex4;

#define VOXY_LOD_WAVE_HEIGHT       0.75
#define VOXY_LOD_SAMPLE_DISTANCE   13.0
#define VOXY_LOD_ANIM_SPEED        1.0
#define VOXY_LOD_WATER_PARALLAX    1
#define VOXY_LOD_MAT_ID_WATER      6.0
#define VOXY_LOD_MAT_ID_GLASS      7.0
#define VOXY_LOD_MAT_ID_ICE        8.0
#define VOXY_LOD_UNMAPPED_IS_WATER 1

float voxyPackTwo4BitTo8Bit(float a, float b)
{
    a = floor(clamp(a, 0.0, 1.0) * 15.0);
    b = floor(clamp(b, 0.0, 1.0) * 15.0);
    return (a * exp2(4.0) + b) / (exp2(8.0) - 1.0);
}

float voxyPackTwo8BitTo16Bit(float a, float b)
{
    a = floor(clamp(a, 0.0, 1.0) * 255.0);
    b = floor(clamp(b, 0.0, 1.0) * 255.0);
    return (a * exp2(8.0) + b) / (exp2(16.0) - 1.0);
}

/* >>> VOXY_SHARED_WATER_BEGIN >>> */

/* ---------------------------------------------------------------- helpers --
 * Ported verbatim from SEUS Renewed's own water shader. The comments cite the
 * original pack, gbuffers_water.fsh (":N") and gbuffers_water.vsh (":N").
 */

vec2 voxyEncodeNormal(vec3 n) {                      /* Common.inc:16 */
    float p = sqrt(n.z * 8.0 + 8.0);
    return n.xy / p + 0.5;
}

float voxyCurveBlockLightTorch(float blockLight) {   /* :306-314 */
    float falloff = 10.0;
    blockLight = exp(-(1.0 - blockLight) * falloff);
    return max(0.0, blockLight - exp(-falloff));
}

float voxyAlmostIdentity(float x, float m, float n) {   /* :156-165 */
    if (x > m) return x;
    float a = 2.0 * n - m;
    float b = 2.0 * m - 3.0 * n;
    float t = x / m;
    return (a * t + b) * t * t + n;
}

/* :127-148. The pack calls texture2D() here, which needs implicit derivatives;
 * Voxy discards helper invocations before this code runs, so derivatives are
 * undefined.  Pinning mip 0 explicitly changes nothing about the result, because
 * textureSmooth() already does its own bilinear blend by hand and the pack never
 * declares noisetexMipmapEnabled. */
vec4 voxyTextureSmooth(sampler2D tex, vec2 coord) {
    vec2 res = vec2(64.0, 64.0);

    coord *= res;
    coord += 0.5;

    vec2 whole = floor(coord);
    vec2 part  = fract(coord);

    part.x = part.x * part.x * (3.0 - 2.0 * part.x);
    part.y = part.y * part.y * (3.0 - 2.0 * part.y);

    coord = whole + part;

    coord -= 0.5;
    coord /= res;

    return textureLod(tex, coord, 0.0);
}

/* :167-224, verbatim.  `isIce` replaces the pack's isice varying and `time` is
 * FRAME_TIME = frameTimeCounter * ANIMATION_SPEED (gbuffers_water.fsh:84).
 * Six octaves of voxyTextureSmooth, weights 1 / 4.1 / 17.25 / 15.25 / 29.25 /
 * 15.25, exactly as the pack stacks them. */
float voxyGetWaves(vec3 position, float scale, float isIce, float time) {
    float speed = 0.9;
    speed = mix(speed, 0.0, isIce);

    vec2 p = position.xz / 20.0;
    p.xy -= position.y / 20.0;
    p.x = -p.x;
    p.x += (time / 40.0) * speed;
    p.y -= (time / 40.0) * speed;

    float weight = 1.0;
    float weights = weight;
    float allwaves = 0.0;

    float wave = voxyTextureSmooth(noisetex, (p * vec2(2.0, 1.2)) + vec2(0.0,  p.x * 2.1)).x;
    p /= 2.1;  p.y -= (time / 20.0) * speed; p.x -= (time / 30.0) * speed;
    allwaves += wave;

    weight = 4.1; weights += weight;
    wave = voxyTextureSmooth(noisetex, (p * vec2(2.0, 1.4)) + vec2(0.0, -p.x * 2.1)).x;
    p /= 1.5;  p.x += (time / 20.0) * speed;
    wave *= weight;
    allwaves += wave;

    weight = 17.25; weights += weight;
    wave = voxyTextureSmooth(noisetex, (p * vec2(1.0, 0.75)) + vec2(0.0,  p.x * 1.1)).x;
    p /= 1.5;  p.x -= (time / 55.0) * speed;
    wave *= weight;
    allwaves += wave;

    weight = 15.25; weights += weight;
    wave = voxyTextureSmooth(noisetex, (p * vec2(1.0, 0.75)) + vec2(0.0, -p.x * 1.7)).x;
    p /= 1.9;  p.x += (time / 155.0) * speed;
    wave *= weight;
    allwaves += wave;

    weight = 29.25; weights += weight;
    wave = abs(voxyTextureSmooth(noisetex, (p * vec2(1.0, 0.8)) + vec2(0.0, -p.x * 1.7)).x * 2.0 - 1.0);
    p /= 2.0;  p.x += (time / 155.0) * speed;
    wave = 1.0 - voxyAlmostIdentity(wave, 0.2, 0.1);
    wave *= weight;
    allwaves += wave;

    weight = 15.25; weights += weight;
    wave = abs(voxyTextureSmooth(noisetex, (p * vec2(1.0, 0.8)) + vec2(0.0,  p.x * 1.7)).x * 2.0 - 1.0);
    wave = 1.0 - voxyAlmostIdentity(wave, 0.2, 0.1);
    wave *= weight;
    allwaves += wave;

    allwaves /= weights;
    return allwaves;
}

/* :226-254.  The pack computes distAngleWeight and then immediately overwrites
 * it with 1.0 (:237-238), so the varying `distance` it would have needed is
 * never read, and is not reproduced here. */
vec3 voxyGetWaterParallaxCoord(vec3 position, vec3 viewVector, float isIce, float time) {
    vec3 parallaxCoord = position.xyz;

    vec3 stepSize = vec3(0.6 * VOXY_LOD_WAVE_HEIGHT, 0.6 * VOXY_LOD_WAVE_HEIGHT, 0.6);

    float waveHeight = voxyGetWaves(position, 1.0, isIce, time);

    vec3 pCoord = vec3(0.0, 0.0, 1.0);

    vec3 step = viewVector * stepSize;
    float distAngleWeight = 1.0;
    step *= distAngleWeight;

    float sampleHeight = waveHeight;

    for (int i = 0; sampleHeight < pCoord.z && i < 120; ++i) {
        pCoord.xy = mix(pCoord.xy, pCoord.xy + step.xy,
                        clamp((pCoord.z - sampleHeight) /
                              (stepSize.z * 0.2 * distAngleWeight / (-viewVector.z + 0.05)),
                              0.0, 1.0));
        pCoord.z += step.z;
        sampleHeight = voxyGetWaves(position + vec3(pCoord.x, 0.0, pCoord.y), 1.0, isIce, time);
    }

    parallaxCoord = position.xyz + vec3(pCoord.x, 0.0, pCoord.y);
    return parallaxCoord;
}

/* :256-303, verbatim.  `viewSpacePos` replaces "gl_ModelViewMatrix * vertexPos"
 * (the fragment position in view space) and `position` is the ABSOLUTE world
 * position, exactly like the pack's worldPosition varying.  Returns a normal in
 * TANGENT space, as the pack does.  The slope constant is the pack's own
 * 20 * WAVE_HEIGHT / sampleDistance = 20 * 0.75 / 13. */
vec3 voxyGetWavesNormal(vec3 position, float scale, mat3 tbnMatrix, vec3 viewSpacePos,
                        float isIce, float time) {
    vec3 viewVector = normalize(tbnMatrix * viewSpacePos);
    viewVector = normalize(viewVector);

#if VOXY_LOD_WATER_PARALLAX
    position = voxyGetWaterParallaxCoord(position, viewVector, isIce, time);
#endif

    const float sampleDistance = VOXY_LOD_SAMPLE_DISTANCE;

    position -= vec3(0.005, 0.0, 0.005) * sampleDistance;

    float wavesCenter = voxyGetWaves(position, scale, isIce, time);
    float wavesLeft   = voxyGetWaves(position + vec3(0.01 * sampleDistance, 0.0, 0.0), scale, isIce, time);
    float wavesUp     = voxyGetWaves(position + vec3(0.0, 0.0, 0.01 * sampleDistance), scale, isIce, time);

    vec3 wavesNormal;
    wavesNormal.r = wavesCenter - wavesLeft;
    wavesNormal.g = wavesCenter - wavesUp;

    wavesNormal.r *= 20.0 * VOXY_LOD_WAVE_HEIGHT / sampleDistance;
    wavesNormal.g *= 20.0 * VOXY_LOD_WAVE_HEIGHT / sampleDistance;

    wavesNormal.b = 1.0;
    wavesNormal.rgb = normalize(wavesNormal.rgb);

    return wavesNormal.rgb;
}

/* Voxy's face index follows Minecraft's Direction order:
 *   0 DOWN  1 UP  2 NORTH  3 SOUTH  4 WEST  5 EAST     axis = face >> 1
 * (quads.frag already flips it with gl_FrontFacing before handing it over) */
vec3 voxyFaceNormal(uint face) {
    float s = ((face & 1u) == 0u) ? -1.0 : 1.0;
    uint  axis = face >> 1u;
    if (axis == 0u) return vec3(0.0, s, 0.0);
    if (axis == 1u) return vec3(0.0, 0.0, s);
    return vec3(s, 0.0, 0.0);
}

/* TBN, built exactly the way gbuffers_water.vsh:129-160 builds it.  tangent and
 * binormal are the pack's per-face axes, given in world space by the vsh, taken
 * to view space here; `normalView` is the already camera-facing view space
 * normal.  The layout is the pack's own
 *   mat3(tangent.x, binormal.x, normal.x, tangent.y, ..., tangent.z, ...)
 * which makes "v * tbn" evaluate to "v.x*tangent + v.y*binormal + v.z*normal",
 * i.e. the tangent space -> view space transform the pack relies on. */
mat3 voxyBuildTbn(vec3 faceNormalWorld, vec3 normalView, mat3 toView) {
    vec3 tangentW;
    vec3 binormalW;

    if (abs(faceNormalWorld.x) > 0.5) {
        tangentW  = vec3(0.0, 0.0, faceNormalWorld.x > 0.0 ? -1.0 : 1.0);
        binormalW = vec3(0.0, -1.0, 0.0);
    } else if (abs(faceNormalWorld.y) > 0.5) {
        tangentW  = vec3(1.0, 0.0, 0.0);
        binormalW = vec3(0.0, 0.0, 1.0);
    } else {
        tangentW  = vec3(faceNormalWorld.z > 0.0 ? 1.0 : -1.0, 0.0, 0.0);
        binormalW = vec3(0.0, -1.0, 0.0);
    }

    vec3 tangentV  = normalize(toView * tangentW);
    vec3 binormalV = normalize(toView * binormalW);

    return mat3(tangentV.x, binormalV.x, normalView.x,
                tangentV.y, binormalV.y, normalView.y,
                tangentV.z, binormalV.z, normalView.z);
}

/* Block ids.  SEUS Renewed ships no block.properties, so Iris falls back to the
 * pre-1.13 numerical table: water = 8/9, ice = 79, stained glass = 95/160. */
bool voxyIsWaterId(int id) { return id == 8 || id == 9; }
bool voxyIsIceId(int id)   { return id == 79; }

/* <<< VOXY_SHARED_WATER_END <<< */

#define VOXY_FRAME_TIME (frameTimeCounter * VOXY_LOD_ANIM_SPEED)

void voxy_emitFragment(VoxyFragmentParameters parameters)
{
    vec2 lightmap;
    lightmap.x = clamp((parameters.lightMap.x * 33.05 / 32.0) - 1.05 / 32.0, 0.0, 1.0);
    lightmap.y = clamp((parameters.lightMap.y * 33.05 / 32.0) - 1.05 / 32.0, 0.0, 1.0);

    int blockId = int(parameters.customId);
    bool isWater = voxyIsWaterId(blockId);
#if VOXY_LOD_UNMAPPED_IS_WATER
    isWater = isWater || blockId <= 0;
#endif
    bool isIce = !isWater && voxyIsIceId(blockId);

    float materialId = isWater ? VOXY_LOD_MAT_ID_WATER
                     : isIce   ? VOXY_LOD_MAT_ID_ICE
                               : VOXY_LOD_MAT_ID_GLASS;
    float isIceSigned = isIce ? 1.0 : 0.0;

    vec2 ndcXY = gl_FragCoord.xy / vec2(max(viewWidth, 1.0), max(viewHeight, 1.0)) * 2.0 - 1.0;
    const vec2 voxyBayer[16] = vec2[16](
		vec2(0.5, 0.0) / 4.0, vec2(0.5, 2.0) / 4.0, vec2(2.5, 0.0) / 4.0, vec2(2.5, 2.0) / 4.0,
		vec2(0.0, 3.0) / 4.0, vec2(0.0, 1.0) / 4.0, vec2(2.0, 3.0) / 4.0, vec2(2.0, 1.0) / 4.0,
		vec2(3.5, 0.5) / 4.0, vec2(3.5, 2.5) / 4.0, vec2(1.5, 0.5) / 4.0, vec2(1.5, 2.5) / 4.0,
		vec2(3.0, 3.5) / 4.0, vec2(3.0, 1.5) / 4.0, vec2(1.0, 3.5) / 4.0, vec2(1.0, 1.5) / 4.0
	);
	ndcXY += (voxyBayer[int(mod(float(frameCounter), 16.0))] * 2.0 - 1.0) / vec2(max(viewWidth, 1.0), max(viewHeight, 1.0));
    vec4 worldRaw4 = vxViewProjInv * vec4(ndcXY, gl_FragCoord.z * 2.0 - 1.0, 1.0);

    vec3 worldRaw = vec3(0.0);
    vec3 viewPos  = vec3(0.0);
    if (abs(worldRaw4.w) > 1e-6)
    {
        worldRaw = worldRaw4.xyz / worldRaw4.w;
        viewPos  = mat3(vxModelView) * worldRaw + vxModelView[3].xyz;
    }

    vec3 cameraWorld = vxModelViewInv[3].xyz;
    vec3 worldPos = (dot(cameraWorld, cameraWorld) < 1.0) ? worldRaw + cameraPosition : worldRaw;

    vec3 faceNormalWorld = voxyFaceNormal(parameters.face);
    vec3 faceNormalView  = normalize(mat3(vxModelView) * faceNormalWorld);
    bool iceGlassSide = !isWater;
    if (!iceGlassSide && dot(faceNormalView, viewPos) > 0.0) faceNormalView = -faceNormalView;

    bool horizontal = (parameters.face >> 1u) == 0u;
    vec3 waterNormalView;
    if (isWater && horizontal)
    {
        mat3 tbn = voxyBuildTbn(faceNormalWorld, faceNormalView, mat3(vxModelView));
        vec3 wavesNormal = voxyGetWavesNormal(worldPos, 1.0, tbn, viewPos, isIceSigned, VOXY_FRAME_TIME);
        waterNormalView = normalize(wavesNormal * tbn);
    }
    else
    {
        waterNormalView = faceNormalView;
    }

    float torchLight = voxyCurveBlockLightTorch(lightmap.x);
    torchLight = pow(torchLight, 0.25);

    vec4 transparentAlbedo = parameters.sampledColour * parameters.tinting;
    transparentAlbedo.a = parameters.sampledColour.a;

    float packedMat = (materialId + 0.1) / 255.0;
    float packedLM  = voxyPackTwo4BitTo8Bit(torchLight, lightmap.y);

    voxyColortex0 = vec4(0.0, 0.0, 0.0, 0.15);
    voxyColortex3 = vec4(
        voxyPackTwo8BitTo16Bit(packedLM, packedMat),
        voxyPackTwo8BitTo16Bit(transparentAlbedo.r, transparentAlbedo.g),
        voxyPackTwo8BitTo16Bit(transparentAlbedo.b, transparentAlbedo.a),
        1.0
    );
    voxyColortex4 = vec4(voxyEncodeNormal(waterNormalView), 1.0, 1.0);
}

#undef VOXY_FRAME_TIME
