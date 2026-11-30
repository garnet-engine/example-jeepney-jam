// OpenGL wrapper for the hair-card shader in hair_core.glsl.
in vec3 worldPosition;
in vec3 worldNormal;
in vec2 texcoord;
in vec4 vertexColor;
uniform sampler2D base;
uniform vec4 tint;
uniform vec4 userParameters;
out vec4 pixel;
#define SAMPLE_STRANDS(uv) texture(base, uv)
#define DDX(v) dFdx(v)
#define DDY(v) dFdy(v)
#define DISCARD discard
#define LIGHT_COUNT garnetLightCount()
#define LIGHT(i, p, d, r) garnetLight(i, p, d, r)
#define SHADOW(p) garnetShadowVisibility(p)
#define FOG(c, p) garnetFog(c, p)
#define AMBIENT garnetAmbient()
#define EYE_POSITION garnetEyePosition()
#define FRONT_FACING gl_FrontFacing
#define FRAG_COORD gl_FragCoord.xy
#define RESULT(v) pixel = v
#include_core
void main() { HAIR_BODY }
