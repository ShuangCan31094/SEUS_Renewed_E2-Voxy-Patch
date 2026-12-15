/*
================================================================================
 Voxy LOD patch -- OPAQUE pass  (SEUS Renewed E2 base adaptation)
================================================================================
 Voxy appends this file to its own fragment shader (quads.frag) and calls
 voxy_emitFragment() once per visible LOD fragment.

 Base pack scope: opaque terrain only (no LOD water adaptation).
 Writes exactly what E2's gbuffers_terrain.fsh writes (DRAWBUFFERS:012):
   colortex0 (gcolor)  = albedo.rgba
   colortex1 (gdepth)  = [PackTwo8BitTo16Bit(metalness, smoothness),
                          PackTwo8BitTo16Bit(matID, parallaxShadow),
                          EncodeNormal(viewNormal)]
   colortex2 (gnormal) = (mcLightmap.xy, emissive, rainMask)
   colortex3           = unused by terrain, filled neutral
 Material IDs follow gbuffers_terrain.vsh: 1 = terrain, 2 = cross plants,
 3 = leaves.
================================================================================
*/

layout(location = 0) out vec4 voxyColortex0;
layout(location = 1) out vec4 voxyColortex1;
layout(location = 2) out vec4 voxyColortex2;
layout(location = 3) out vec4 voxyColortex3;

/* ------------------------------------------------------------ helpers -----
 * Ported from the pack: DataPacking.inc:43, Common.inc:28, SEUS torch curve.
 */
float voxyPackTwo8BitTo16Bit(float a, float b)
{
	a = clamp(a, 0.0, 1.0);
	b = clamp(b, 0.0, 1.0);
	a = floor(a * 255.0);
	b = floor(b * 255.0);
	float data = a * exp2(8.0) + b;
	return data / (exp2(16.0) - 1.0);
}

vec2 voxyEncodeNormal(vec3 n)
{
	float p = sqrt(n.z * 8.0 + 8.0);
	return n.xy / p + 0.5;
}

float voxyCurveBlockLightTorch(float blockLight)
{
	float falloff = 10.0;
	blockLight = exp(-(1.0 - blockLight) * falloff);
	return max(0.0, blockLight - exp(-falloff));
}

/* Voxy face index follows Minecraft's Direction order:
 * 0 DOWN 1 UP 2 NORTH 3 SOUTH 4 WEST 5 EAST  (axis = face >> 1) */
vec3 voxyFaceNormal(uint face)
{
	float s = ((face & 1u) == 0u) ? -1.0 : 1.0;
	uint  axis = face >> 1u;
	if (axis == 0u) return vec3(0.0, s, 0.0);
	if (axis == 1u) return vec3(0.0, 0.0, s);
	return vec3(s, 0.0, 0.0);
}

/* Cross plants (grass/flowers/crops) are non-shaded models: vanilla shades
 * them with matID 2. Leaves (18/161 pre-1.13 table) take matID 3. */
bool voxyIsCrossPlantModel(uint modelId)
{
	return !modelIsShaded(modelData[modelId]);
}
bool voxyIsLeafId(int id) { return id == 18 || id == 161; }

/* ------------------------------------------------------------- main hook --- */

void voxy_emitFragment(VoxyFragmentParameters parameters)
{
	/* lightmap: same scaling as gbuffers_terrain.vsh:372-373 */
	vec2 blockLight;
	blockLight.x = clamp((parameters.lightMap.x * 33.05 / 32.0) - 1.05 / 32.0, 0.0, 1.0);
	blockLight.y = clamp((parameters.lightMap.y * 33.75 / 32.0) - 1.05 / 32.0, 0.0, 1.0);

	vec4 albedo = parameters.sampledColour * parameters.tinting;
	albedo.a = parameters.sampledColour.a;

	int blockId = int(parameters.customId);
	bool isLeaf = voxyIsLeafId(blockId);
	bool isCrossPlant = voxyIsCrossPlantModel(parameters.modelId);
	if (isLeaf) isCrossPlant = false;

	/* positions from Voxy depth: needed for the camera-facing normal fix */
	vec2 ndcXY = gl_FragCoord.xy / vec2(max(viewWidth, 1.0), max(viewHeight, 1.0)) * 2.0 - 1.0;
	const vec2 voxyBayer[16] = vec2[16](
		vec2(0.5, 0.0) / 4.0, vec2(0.5, 2.0) / 4.0, vec2(2.5, 0.0) / 4.0, vec2(2.5, 2.0) / 4.0,
		vec2(0.0, 3.0) / 4.0, vec2(0.0, 1.0) / 4.0, vec2(2.0, 3.0) / 4.0, vec2(2.0, 1.0) / 4.0,
		vec2(3.5, 0.5) / 4.0, vec2(3.5, 2.5) / 4.0, vec2(1.5, 0.5) / 4.0, vec2(1.5, 2.5) / 4.0,
		vec2(3.0, 3.5) / 4.0, vec2(3.0, 1.5) / 4.0, vec2(1.0, 3.5) / 4.0, vec2(1.0, 1.5) / 4.0
	);
	ndcXY += (voxyBayer[int(mod(float(frameCounter), 16.0))] * 2.0 - 1.0) / vec2(max(viewWidth, 1.0), max(viewHeight, 1.0));
	vec4 worldRaw4 = vxViewProjInv * vec4(ndcXY, gl_FragCoord.z * 2.0 - 1.0, 1.0);
	vec3 viewPos = vec3(0.0);
	if (abs(worldRaw4.w) > 1e-6)
	{
		vec3 worldRaw = worldRaw4.xyz / worldRaw4.w;
		viewPos = mat3(vxModelView) * worldRaw + vxModelView[3].xyz;
	}

	/* geometric face normal -> view space, repair Voxy's inward box faces */
	vec3 faceNormalWorld = voxyFaceNormal(parameters.face);
	vec3 faceNormalView = normalize(mat3(vxModelView) * faceNormalWorld);
	if (dot(faceNormalView, viewPos) > 0.0) faceNormalView = -faceNormalView;
	vec2 normalEnc = voxyEncodeNormal(faceNormalView);

	/* torch curve: pack applies CurveBlockLightTorch + pow 0.25 chain */
	vec2 mcLightmap = blockLight;
	mcLightmap.x = voxyCurveBlockLightTorch(mcLightmap.x);
	mcLightmap.x = pow(mcLightmap.x, 0.25);

	float matId = isLeaf ? 3.0 : (isCrossPlant ? 2.0 : 1.0);

	/* E2 solid gbuffer layout (GBufferData.inc OutputGBufferDataSolid) */
	voxyColortex0 = albedo;
	voxyColortex1 = vec4(
		voxyPackTwo8BitTo16Bit(0.0, 0.0),                    /* metalness=0, smoothness=0 (LOD atlas has no specular) */
		voxyPackTwo8BitTo16Bit((matId + 0.1) / 255.0, 1.0),  /* materialID, parallaxShadow=1 (no parallax map) */
		normalEnc);
	voxyColortex2 = vec4(mcLightmap.xy, 0.0, 0.0);           /* raw lightmap, emissive=0, rainMask=0 */
	voxyColortex3 = vec4(0.0, 0.0, 0.0, 1.0);                /* terrain never reads this */
}
