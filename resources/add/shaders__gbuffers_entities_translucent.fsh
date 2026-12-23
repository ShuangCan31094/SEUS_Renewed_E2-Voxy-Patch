#version 330 compatibility

/*
 _______ _________ _______  _______  _ 
(  ____ \\__   __/(  ___  )(  ____ )( )
| (    \/   ) (   | (   ) || (    )|| |
| (_____    | |   | |   | || (____)|| |
(_____  )   | |   | |   | ||  _____)| |
      ) |   | |   | |   | || (      (_)
/\____) |   | |   | (___) || )       _ 
\_______)   )_(   (_______)|/       (_)

Do not modify this code until you have read the LICENSE.txt contained in the root directory of this shaderpack!

*/



////////////////////////////////////////////////////ADJUSTABLE VARIABLES/////////////////////////////////////////////////////////



///////////////////////////////////////////////////END OF ADJUSTABLE VARIABLES///////////////////////////////////////////////////




#define LABPBR // Enables LabPBR 1.3 resource pack support.
#define ENTITY_STATUS_COLOR // Enables vanilla Minecraft entity color changing (red when hurt, creeper flashing when exploding). 

/* RENDERTARGETS: 0,1,2,10 */

in vec4 color;
in vec4 texcoord;
in vec4 vertexPos;

in vec3 normal;

in vec2 blockLight;

in float materialIDs;

in vec3 viewPos;

in vec4 originalNDCPos;

#include "Uniforms.inc"
#include "Common.inc"
#include "GBufferData.inc"



mat3 BuildCotangentFrame(vec3 N, vec3 p, vec2 uv)
{
	vec3 dp1 = dFdx(p);
	vec3 dp2 = dFdy(p);
	vec2 duv1 = dFdx(uv);
	vec2 duv2 = dFdy(uv);

	vec3 dp2perp = cross(dp2, N);
	vec3 dp1perp = cross(N, dp1);
	vec3 T = dp2perp * duv1.x + dp1perp * duv2.x;
	vec3 B = dp2perp * duv1.y + dp1perp * duv2.y;

	float tLen2 = dot(T, T);
	float bLen2 = dot(B, B);
	if (max(tLen2, bLen2) < 1e-24)
	{
		return mat3(vec3(0.0), vec3(0.0), N);
	}

	// Orthogonalize and normalize T/B independently so stretched UVs never squash tangent normals
	T = (tLen2 >= 1e-24) ? T * inversesqrt(tLen2) : vec3(0.0);
	B = (bLen2 >= 1e-24) ? B * inversesqrt(bLen2) : vec3(0.0);
	T -= N * dot(T, N);
	B -= N * dot(B, N);
	tLen2 = dot(T, T);
	bLen2 = dot(B, B);
	T = (tLen2 >= 1e-12) ? T * inversesqrt(tLen2) : vec3(0.0);
	B = (bLen2 >= 1e-12) ? B * inversesqrt(bLen2) : vec3(0.0);

	return mat3(T, B, N);
}

vec2 SampleLabPBRHeightBevel(sampler2D normalMap, vec2 uv, float centerHeight)
{
	vec2 texSize = vec2(textureSize(normalMap, 0));
	if (texSize.x <= 1.0 || texSize.y <= 1.0)
		return vec2(0.0);

	vec2 texelStep = 1.0 / texSize;
	vec2 texelFrac = fract(uv * texSize);

	float hL = texture2D(normalMap, uv - vec2(texelStep.x, 0.0)).a;
	float hR = texture2D(normalMap, uv + vec2(texelStep.x, 0.0)).a;
	float hD = texture2D(normalMap, uv - vec2(0.0, texelStep.y)).a;
	float hU = texture2D(normalMap, uv + vec2(0.0, texelStep.y)).a;

	const float bevelWidth = 0.25;
	float edgeL = 1.0 - smoothstep(0.0, bevelWidth, texelFrac.x);
	float edgeR = smoothstep(1.0 - bevelWidth, 1.0, texelFrac.x);
	float edgeD = 1.0 - smoothstep(0.0, bevelWidth, texelFrac.y);
	float edgeU = smoothstep(1.0 - bevelWidth, 1.0, texelFrac.y);

	return vec2(
		(hL - centerHeight) * edgeL + (centerHeight - hR) * edgeR,
		(hD - centerHeight) * edgeD + (centerHeight - hU) * edgeU
	);
}

float CurveBlockLightTorch2(float blockLight)
{

	float falloff = 10.0;

	blockLight = exp(-(1.0 - blockLight) * falloff);
	blockLight = max(0.0, blockLight - exp(-falloff));

	return blockLight;
}

void main() 
{	
	{
		vec3 spos = originalNDCPos.xyz / originalNDCPos.w;
		if (spos.STEREO_HALF_AXIS < -1.0 || spos.STEREO_HALF_AXIS > 1.0)
		{
			discard;
		}
	}

	vec4 albedo = texture2D(texture, texcoord.st);
	albedo *= color;

	// albedo.a = albedo.a > 0.5 ? 1.0 : 0.0;

	// if (albedo.a < 0.5)
	// {
	// 	discard;
	// }



#ifdef ENTITY_STATUS_COLOR
	albedo.rgb = mix(albedo.rgb, entityColor.rgb, vec3(entityColor.a));
#endif



	//Fix wrong normals on some entities
	vec3 constructedNormal = normalize(cross(dFdx(viewPos), dFdy(viewPos)));

	if (dot(constructedNormal, normal) > 0.1)
	{
		constructedNormal = normal;
	}

	vec4 normalTex = texture2D(normals, texcoord.st);
	vec4 specTex = texture2D(specular, texcoord.st);

	#ifdef LABPBR
	float smoothness = clamp(specTex.r, 0.0, 0.92);
	float metallic = (specTex.g * 255.0 >= 229.5) ? 1.0 : specTex.g;
	float emissive = (specTex.a * 255.0 >= 254.5) ? 0.0 : clamp(specTex.a * (255.0 / 254.0), 0.0, 1.0);
	float materialAO = normalTex.b;
	vec2 normalXY = normalTex.rg * 2.0 - 1.0;

	// Smooth LabPBR heightmap edge bevel (matches reference pack v1.0.1: keeps pixel center flat)
	vec2 heightBevel = SampleLabPBRHeightBevel(normals, texcoord.st, normalTex.a);
	normalXY += heightBevel * 1.5;
	float xyLen2 = dot(normalXY, normalXY);
	if (xyLen2 > 0.98)
	{
		normalXY *= inversesqrt(xyLen2) * sqrt(0.98);
	}

	float normalZ = sqrt(max(0.0, 1.0 - dot(normalXY, normalXY)));
	vec3 tangentNormal = normalize(vec3(normalXY, normalZ));
	#else
	float smoothness = specTex.r;
	float metallic = specTex.g;
	float emissive = 0.0;
	float materialAO = 1.0;
	vec3 tangentNormal = normalize(normalTex.xyz * 2.0 - 1.0);
	#endif

	// Apply normal map via screen-space cotangent frame (works for armor, held tools & entities)
	mat3 cotangentTBN = BuildCotangentFrame(constructedNormal, viewPos, texcoord.st);
	vec3 mappedNormal = normalize(cotangentTBN * tangentNormal);
	if (dot(mappedNormal, constructedNormal) > 0.0)
	{
		constructedNormal = mappedNormal;
	}
	vec3 rawAlbedoRgb = albedo.rgb;
	albedo.rgb *= materialAO;







	vec2 mcLightmap = blockLight.xy;

	mcLightmap.x = CurveBlockLightTorch2(mcLightmap.x);
	mcLightmap.x = pow(mcLightmap.x, 0.25);
	mcLightmap.x += rand(vertexPos.xy + sin(frameTimeCounter)).x * (1.5 / 255.0);

	

	// gl_FragData[0] = albedo;
	// gl_FragData[1] = vec4(mcLightmap.xy, emissive, albedo.a);
	// gl_FragData[2] = vec4(normalEnc.xy, 0.0, albedo.a);
	// gl_FragData[3] = vec4(smoothness, metallic, (materialIDs + 0.1) / 255.0, albedo.a);



	GBufferData data;

	data.albedo = albedo;
	data.normal = constructedNormal;
	data.mcLightmap = mcLightmap;
	data.smoothness = smoothness;
	data.metalness = metallic;
	data.materialID = 9.0;
	data.emissive = emissive;
	data.parallaxShadow = 1.0;

	vec4 fragout0, fragout1, fragout2;


	OutputGBufferDataSolid(data, fragout0, fragout1, fragout2);


	if (albedo.a < 0.01)
		discard;

	if (albedo.a >= 0.995)
	{
		gl_FragData[0] = vec4(fragout0.rgb, 1.0);
		gl_FragData[1] = fragout1;
		gl_FragData[2] = fragout2;
		gl_FragData[3] = vec4(0.0, 0.0, 0.0, 0.0);
	}
	else
	{
		vec3 transN = (dot(normal, normal) > 1e-6) ? normalize(normal) : vec3(0.0, 1.0, 0.0);
		vec3 transSunDir = (dot(sunPosition, sunPosition) > 1e-6) ? normalize(sunPosition) : vec3(0.35, 0.85, 0.42);
		float transSunDot = dot(transN, transSunDir) * 0.5 + 0.5;
		float transKeyDot = dot(transN, normalize(vec3(0.35, 0.85, 0.42))) * 0.5 + 0.5;
		float transShade = clamp(mix(transKeyDot, transSunDot, 0.45) * 0.35 + 0.85, 0.80, 1.15);
		float transLight = clamp(max(blockLight.x, blockLight.y) * 0.75 + 0.25, 0.25, 1.0);
		float transA = clamp(albedo.a * 0.58, 0.0, 0.65);
		vec3 transRgb = clamp(rawAlbedoRgb * transShade * transLight, 0.0, 1.0);

		gl_FragData[0] = vec4(0.0, 0.0, 0.0, 0.0);
		gl_FragData[1] = fragout1;
		gl_FragData[2] = fragout2;
		gl_FragData[3] = vec4(transRgb * transA, transA);
	}



}