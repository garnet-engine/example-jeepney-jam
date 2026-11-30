// OpenGL wrapper for the sky shader in sky_core.glsl.
in vec3 worldPosition;
in vec3 worldNormal;
in vec2 texcoord;
in vec4 vertexColor;
uniform sampler2D base;
uniform vec4 tint;
uniform vec4 userParameters;
out vec4 pixel;
#define SAMPLE_MARKS(uv) texture(base, uv)
#define LIGHT_COUNT garnetLightCount()
#define LIGHT(i, p, d, r) garnetLight(i, p, d, r)
#define SHADOW(p) garnetShadowVisibility(p)
#define FOG(c, p) garnetFog(c, p)
#define FOG_COLOR(d) garnetFogColor(d)
#define AMBIENT garnetAmbient()
#define EYE_POSITION garnetEyePosition()
#define FRONT_FACING gl_FrontFacing
#define FRAG_COORD gl_FragCoord.xy
#define RESULT(v) pixel = v
#include_core
void main() { SKY_BODY }
