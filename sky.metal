// Metal wrapper for the sky shader in sky_core.glsl.
#define vec2 float2
#define vec3 float3
#define vec4 float4
#define SAMPLE_MARKS(uv) base.sample(filtering, uv)
#define LIGHT_COUNT garnetLightCount(garnet_environment)
#define LIGHT(i, p, d, r) garnetLight(GARNET_LIGHTS, i, p, d, r)
#define SHADOW(p) garnetShadowVisibility(GARNET_SHADOW, p)
#define FOG(c, p) garnetFog(garnet_environment, c, p)
#define FOG_COLOR(d) garnetFogColor(garnet_environment, d)
#define AMBIENT garnetAmbient(garnet_environment)
#define EYE_POSITION garnetEyePosition(garnet_environment)
#define FRONT_FACING front
#define FRAG_COORD input.position.xy
#define RESULT(v) return v
#include_core
fragment float4 mesh3d_fragment(Mesh3DVertex input [[stage_in]], texture2d<float> base [[texture(0)]],
                                sampler filtering [[sampler(0)]], constant float4 &userParameters [[buffer(4)]],
                                constant float4 &material [[buffer(0)]], bool front [[front_facing]],
                                GARNET_LIGHTING_PARAMETERS) {
  float3 worldPosition = input.world_position;
  float3 worldNormal = input.normal;
  float2 texcoord = input.uv;
  float4 vertexColor = input.vertex_color;
  float4 tint = float4(input.color, material.x);
  SKY_BODY
}
