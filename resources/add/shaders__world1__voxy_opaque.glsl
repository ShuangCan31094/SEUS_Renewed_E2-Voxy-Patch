/*
================================================================================
 Voxy LOD patch -- OPAQUE pass  (SEUS Renewed E2 -- world variants)
================================================================================
 Base pack scope: opaque terrain only (no LOD water adaptation).
 Writes the world-variant gbuffers_terrain.fsh layout (DRAWBUFFERS:0123):
   colortex0 = albedo.rgba
   colortex1 = (mcLightmap.xy, emissive, parallaxShadow)
   colortex2 = (encodedNormal.xy, blockLight, albedo.a)
   colortex3 = (smoothness, metallic, (materialID+0.1)/255, albedo.a)
 Material IDs: 1 = terrain, 2 = cross plants, 3 = leaves.
================================================================================
*/

layout(location = 0) out vec4 voxyColortex0;
layout(location = 1) out vec4 voxyColortex1;
layout(location = 2) out vec4 voxyColortex2;
layout(location = 3) out vec4 voxyColortex3;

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

vec3 voxyFaceNormal(uint face)
{
	float s = ((face & 1u) == 0u) ? -1.0 : 1.0;
	uint  axis = face >> 1u;
	if (axis == 0u) return vec3(0.0, s, 0.0);
	if (axis == 1u) return vec3(0.0, 0.0, s);
	return vec3(s, 0.0, 0.0);
}

bool voxyIsCrossPlantModel(uint modelId)
{
	return !modelIsShaded(modelData[modelId]);
}
bool voxyIsLeafId(int id) { return id == 18 || id == 161; }

void voxy_emitFragment(VoxyFragmentParameters parameters)
{
	vec2 blockLight;
	blockLight.x = clamp((parameters.lightMap.x * 33.05 / 32.0) - 1.05 / 32.0, 0.0, 1.0);
	blockLight.y = clamp((parameters.lightMap.y * 33.75 / 32.0) - 1.05 / 32.0, 0.0, 1.0);

	vec4 albedo = parameters.sampledColour * parameters.tinting;
	albedo.a = parameters.sampledColour.a;

	int blockId = int(parameters.customId);
	bool isLeaf = voxyIsLeafId(blockId);
	bool isCrossPlant = voxyIsCrossPlantModel(parameters.modelId);
	if (isLeaf) isCrossPlant = false;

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

	vec3 faceNormalWorld = voxyFaceNormal(parameters.face);
	vec3 faceNormalView = normalize(mat3(vxModelView) * faceNormalWorld);
	if (dot(faceNormalView, viewPos) > 0.0) faceNormalView = -faceNormalView;
	vec2 normalEnc = voxyEncodeNormal(faceNormalView);

	vec2 mcLightmap = blockLight;
	mcLightmap.x = voxyCurveBlockLightTorch(mcLightmap.x);
	mcLightmap.x = pow(mcLightmap.x, 0.25);

	float matId = isLeaf ? 3.0 : (isCrossPlant ? 2.0 : 1.0);

	voxyColortex0 = albedo;
	voxyColortex1 = vec4(mcLightmap.xy, 0.0, 1.0);
	voxyColortex2 = vec4(normalEnc.xy, blockLight.x, albedo.a);
	voxyColortex3 = vec4(0.0, 0.0, (matId + 0.1) / 255.0, albedo.a);
}
