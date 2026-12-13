struct _Array_std140_matrix_float_4_4_32
{
    column_major float4x4 data[32];
};

struct _Array_std140_vector_float_4_23
{
    float4 data[23];
};

struct _Array_std140_matrix_float_4_4_128
{
    column_major float4x4 data[128];
};

struct _Array_std140_vector_float_4_6
{
    float4 data[6];
};

struct _Array_std140_vector_float_4_8
{
    float4 data[8];
};

struct _Array_std140_vector_float_4_48
{
    float4 data[48];
};

struct _Array_std140_vector_float_4_15
{
    float4 data[15];
};

struct _Array_std140_vector_float_4_2
{
    float4 data[2];
};

cbuffer ToonParameters_std140 : register(b9, space0)
{
    float parameters_wear : packoffset(c0);
    int parameters_finish : packoffset(c0.y);
    int parameters_perVertex : packoffset(c0.z);
};

cbuffer Draw3D_std140 : register(b2, space0)
{
    column_major float4x4 draw_viewProjection : packoffset(c0);
    _Array_std140_matrix_float_4_4_32 draw_models : packoffset(c4);
    float4 draw_tint : packoffset(c132);
    float4 draw_material : packoffset(c133);
    float4 draw_attributes : packoffset(c134);
    float4 draw_uvU : packoffset(c135);
    float4 draw_uvV : packoffset(c136);
    _Array_std140_vector_float_4_23 draw_environment : packoffset(c137);
    float4 draw_options : packoffset(c160);
    column_major float4x4 draw_shadowView : packoffset(c161);
    float4 draw_shadow : packoffset(c165);
    _Array_std140_matrix_float_4_4_128 draw_joints : packoffset(c166);
    float4 draw_physical : packoffset(c678);
    float4 draw_emission : packoffset(c679);
    float4 draw_mapFlags : packoffset(c680);
    _Array_std140_vector_float_4_6 draw_diffuseProbe : packoffset(c681);
    _Array_std140_vector_float_4_8 draw_spotCones : packoffset(c687);
    _Array_std140_vector_float_4_48 draw_boundShadow : packoffset(c695);
    float4 draw_outline : packoffset(c743);
    float4 draw_clipPlane : packoffset(c744);
    column_major float4x4 draw_inverseViewProjection : packoffset(c745);
    float4 draw_sceneDepthParams : packoffset(c749);
    _Array_std140_vector_float_4_15 draw_cascadeShadow : packoffset(c750);
    _Array_std140_vector_float_4_2 draw_sceneEnv : packoffset(c765);
    float4 draw_lightmap : packoffset(c767);
    float4 draw_lightmapRect : packoffset(c768);
    column_major float4x4 draw_previousViewProjection : packoffset(c769);
    column_major float4x4 draw_previousModel : packoffset(c773);
    float4 draw_probeBoundsMin : packoffset(c777);
    float4 draw_probeBoundsMax : packoffset(c778);
    float4 draw_probeGrid : packoffset(c779);
    float4 draw_clusterParams : packoffset(c780);
    float4 draw_reflectionBoundsMin : packoffset(c781);
    float4 draw_reflectionBoundsMax : packoffset(c782);
    float4 draw_reflectionOrigin : packoffset(c783);
    _Array_std140_vector_float_4_2 draw_morphWeights : packoffset(c784);
    float4 draw_morphParams : packoffset(c786);
    float4 draw_clusterGridParams : packoffset(c787);
    float4 draw_clusterDepthParams : packoffset(c788);
    float4 draw_clusterViewZ : packoffset(c789);
    float4 draw_instanceParams : packoffset(c790);
};

Texture2D<float4> base : register(t0, space0);
SamplerState _base_sampler : register(s0, space0);
Texture2D<float4> shadowImage : register(t1, space0);
SamplerState _shadowImage_sampler : register(s1, space0);

static float4 gl_FragCoord;
static bool gl_FrontFacing;
static float3 input_worldPosition;
static float4 input_vertexColor;
static float2 input_texcoord;
static float3 input_worldNormal;
static float4 entryPointParam_toonFragment;

struct SPIRV_Cross_Input
{
    float3 input_worldPosition : TEXCOORD0;
    float3 input_worldNormal : TEXCOORD1;
    float2 input_texcoord : TEXCOORD2;
    float4 input_vertexColor : TEXCOORD3;
    float3 garnet_link4 : TEXCOORD4;
    float2 garnet_link5 : TEXCOORD5;
    float2 garnet_link6 : TEXCOORD6;
    float2 garnet_link7 : TEXCOORD7;
    float4 garnet_link8 : TEXCOORD8;
    float4 garnet_link9 : TEXCOORD9;
    float4 garnet_link10 : TEXCOORD10;
    float4 gl_FragCoord : SV_Position;
    bool gl_FrontFacing : SV_IsFrontFace;
};

struct SPIRV_Cross_Output
{
    float4 entryPointParam_toonFragment : SV_Target0;
};

uint2 spvTextureSize(Texture2D<float4> Tex, uint Level, out uint Param)
{
    uint2 ret;
    Tex.GetDimensions(Level, ret.x, ret.y, Param);
    return ret;
}

void frag_main()
{
    bool _2919 = false;
    float wear;
    int finish;
    float3 albedo;
    if (parameters_perVertex != 0)
    {
        int code = int(input_vertexColor.w * 64.0f);
        int finish_1 = code / 5;
        wear = float(code - (finish_1 * 5)) * 0.25f;
        finish = finish_1;
        albedo = input_vertexColor.xyz;
    }
    else
    {
        wear = parameters_wear;
        finish = parameters_finish;
        albedo = draw_tint.xyz;
    }
    float4 _sampled = base.Sample(_base_sampler, input_texcoord);
    float _223 = wear;
    float grime = _sampled.z * _223;
    bool _226 = finish == 0;
    bool _16;
    if (_226)
    {
        _16 = true;
    }
    else
    {
        _16 = finish == 5;
    }
    if (_16)
    {
        _16 = true;
    }
    else
    {
        _16 = finish == 8;
    }
    float rust;
    float bare;
    float3 under;
    if (_16)
    {
        float _246 = 0.20000000298023223876953125f * wear;
        float chip = smoothstep(0.86000001430511474609375f - _246, 0.87999999523162841796875f - _246, _sampled.x) * step(0.00999999977648258209228515625f, wear);
        if (finish == 5)
        {
            under = albedo * 0.550000011920928955078125f;
        }
        else
        {
            if (finish == 8)
            {
                under = albedo * 1.25f;
            }
            else
            {
                under = float3(0.579999983310699462890625f, 0.60000002384185791015625f, 0.579999983310699462890625f);
            }
        }
        if (_226)
        {
            rust = chip;
        }
        else
        {
            rust = 0.0f;
        }
        if (_226)
        {
            bare = (smoothstep(0.62000000476837158203125f, 0.7799999713897705078125f, _sampled.y) * wear) * (0.4000000059604644775390625f + chip);
        }
        else
        {
            bare = 0.0f;
        }
        float _305 = rust;
        rust = bare;
        bare = _305;
        albedo = lerp(albedo, under, chip.xxx);
    }
    else
    {
        if (finish == 1)
        {
            rust = smoothstep(0.550000011920928955078125f, 0.75f, _sampled.y) * wear;
            bare = 1.0f;
        }
        else
        {
            if (finish == 6)
            {
                float _327 = 0.180000007152557373046875f * wear;
                albedo = lerp(albedo, albedo * float3(0.7799999713897705078125f, 0.7599999904632568359375f, 0.7200000286102294921875f), smoothstep(0.839999973773956298828125f - _327, 0.86000001430511474609375f - _327, _sampled.x).xxx);
            }
            else
            {
                if (finish == 2)
                {
                    albedo = lerp(albedo, albedo * float3(1.0499999523162841796875f, 1.0f, 0.85000002384185791015625f), (_sampled.y * 0.5f).xxx);
                }
            }
            rust = 0.0f;
            bare = 0.0f;
        }
    }
    float _377 = clamp(draw_sceneEnv.data[0].w, 0.0f, 1.0f);
    bool _379 = finish == 10;
    float glowFactor;
    if (_379)
    {
        if (wear <= 0.100000001490116119384765625f)
        {
            glowFactor = 1.0f;
        }
        else
        {
            if (wear <= 0.3499999940395355224609375f)
            {
                glowFactor = smoothstep(0.0500000007450580596923828125f, 0.550000011920928955078125f, _377);
            }
            else
            {
                glowFactor = smoothstep(0.1500000059604644775390625f + (wear * 0.25f), 0.7200000286102294921875f, _377);
            }
        }
    }
    else
    {
        glowFactor = 0.0f;
    }
    bool _409 = finish != 10;
    if (_409)
    {
        float3 _415 = albedo;
        float3 albedo_1 = lerp(_415, float3(0.4799999892711639404296875f, 0.20000000298023223876953125f, 0.07999999821186065673828125f), (clamp(rust, 0.0f, 1.0f) * 0.85000002384185791015625f).xxx) * (1.0f - (0.300000011920928955078125f * clamp(grime, 0.0f, 1.0f)));
        if (finish != 4)
        {
            _16 = finish != 7;
        }
        else
        {
            _16 = false;
        }
        if (_16)
        {
            albedo = lerp(albedo_1, albedo_1 * 0.550000011920928955078125f, (smoothstep(0.86000001430511474609375f, 0.89999997615814208984375f, _sampled.w) * wear).xxx);
        }
        else
        {
            albedo = albedo_1;
        }
    }
    float3 _454 = normalize(input_worldNormal);
    if (!gl_FrontFacing)
    {
        under = -_454;
    }
    else
    {
        under = _454;
    }
    float3 _477 = draw_environment.data[2].xyz - input_worldPosition;
    float3 _478 = normalize(_477);
    if (_409)
    {
        float3 _481 = abs(under);
        float _482 = _481.y;
        float2 plane;
        if (_482 > 0.699999988079071044921875f)
        {
            plane = input_worldPosition.xz;
        }
        else
        {
            if (_481.x > _481.z)
            {
                plane = input_worldPosition.zy;
            }
            else
            {
                plane = input_worldPosition.xy;
            }
        }
        float _501 = smoothstep(28.0f, 6.0f, length(_477));
        float _504 = smoothstep(0.60000002384185791015625f, 0.20000000298023223876953125f, _482);
        float _1751;
        float3 _1752;
        if (finish == 6)
        {
            float2 _1864 = plane * 22.0f;
            float2 _2252 = floor(_1864);
            float2 _2253 = frac(_1864);
            float2 _2258 = (_2253 * _2253) * (3.0f.xx - (_2253 * 2.0f));
            float _2262 = _2258.x;
            float2 _1872 = (plane * 0.699999988079071044921875f) + 4.0f.xx;
            float2 _2297 = floor(_1872);
            float2 _2298 = frac(_1872);
            float2 _2303 = (_2298 * _2298) * (3.0f.xx - (_2298 * 2.0f));
            float _2307 = _2303.x;
            float2 _1881 = floor(plane * 1.60000002384185791015625f) + 11.0f.xx;
            float2 _2342 = floor(_1881);
            float2 _2343 = frac(_1881);
            float2 _2348 = (_2343 * _2343) * (3.0f.xx - (_2343 * 2.0f));
            float _2352 = _2348.x;
            float2 _1889 = (plane * 1.39999997615814208984375f) + 7.0f.xx;
            float2 _2387 = floor(_1889);
            float2 _2388 = frac(_1889);
            float2 _2393 = (_2388 * _2388) * (3.0f.xx - (_2388 * 2.0f));
            float _2397 = _2393.x;
            float2 _1896 = (plane * 0.3499999940395355224609375f) + 2.0f.xx;
            float2 _2432 = floor(_1896);
            float2 _2433 = frac(_1896);
            float2 _2438 = (_2433 * _2433) * (3.0f.xx - (_2433 * 2.0f));
            float _2442 = _2438.x;
            float _1903 = (((1.0f + (((lerp(lerp(frac(sin(dot(_2252, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_2252 + float2(1.0f, 0.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _2262), lerp(frac(sin(dot(_2252 + float2(0.0f, 1.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_2252 + 1.0f.xx, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _2262), _2258.y) - 0.5f) * 0.14000000059604644775390625f) * _501)) * (1.0f + ((lerp(lerp(frac(sin(dot(_2297, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_2297 + float2(1.0f, 0.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _2307), lerp(frac(sin(dot(_2297 + float2(0.0f, 1.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_2297 + 1.0f.xx, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _2307), _2303.y) - 0.5f) * 0.2199999988079071044921875f))) * (1.0f - (0.070000000298023223876953125f * step(0.680000007152557373046875f, lerp(lerp(frac(sin(dot(_2342, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_2342 + float2(1.0f, 0.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _2352), lerp(frac(sin(dot(_2342 + float2(0.0f, 1.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_2342 + 1.0f.xx, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _2352), _2348.y))))) * (1.0f - ((0.37999999523162841796875f * (smoothstep(0.017999999225139617919921875f, 0.0f, abs(lerp(lerp(frac(sin(dot(_2387, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_2387 + float2(1.0f, 0.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _2397), lerp(frac(sin(dot(_2387 + float2(0.0f, 1.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_2387 + 1.0f.xx, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _2397), _2393.y) - 0.5f)) * step(0.550000011920928955078125f, lerp(lerp(frac(sin(dot(_2432, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_2432 + float2(1.0f, 0.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _2442), lerp(frac(sin(dot(_2432 + float2(0.0f, 1.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_2432 + 1.0f.xx, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _2442), _2438.y)))) * _501));
            _1752 = 1.0f.xxx;
            _1751 = _1903;
        }
        else
        {
            if (finish == 0)
            {
                float2 _1849 = float2(plane.x * 2.0f, plane.y * 18.0f);
                float2 _2162 = floor(_1849);
                float2 _2163 = frac(_1849);
                float2 _2168 = (_2163 * _2163) * (3.0f.xx - (_2163 * 2.0f));
                float _2172 = _2168.x;
                float2 _1857 = (plane * 0.89999997615814208984375f) + 3.0f.xx;
                float2 _2207 = floor(_1857);
                float2 _2208 = frac(_1857);
                float2 _2213 = (_2208 * _2208) * (3.0f.xx - (_2208 * 2.0f));
                float _2217 = _2213.x;
                _1752 = lerp(1.0f.xxx, float3(1.059999942779541015625f, 1.03999996185302734375f, 0.980000019073486328125f), smoothstep(0.550000011920928955078125f, 0.800000011920928955078125f, lerp(lerp(frac(sin(dot(_2207, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_2207 + float2(1.0f, 0.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _2217), lerp(frac(sin(dot(_2207 + float2(0.0f, 1.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_2207 + 1.0f.xx, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _2217), _2213.y)).xxx);
                _1751 = 1.0f + (((lerp(lerp(frac(sin(dot(_2162, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_2162 + float2(1.0f, 0.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _2172), lerp(frac(sin(dot(_2162 + float2(0.0f, 1.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_2162 + 1.0f.xx, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _2172), _2168.y) - 0.5f) * 0.100000001490116119384765625f) * _501);
            }
            else
            {
                if (finish == 5)
                {
                    float2 _1823 = plane * float2(0.800000011920928955078125f, 4.0f);
                    float2 _2117 = floor(_1823);
                    float2 _2118 = frac(_1823);
                    float2 _2123 = (_2118 * _2118) * (3.0f.xx - (_2118 * 2.0f));
                    float _2127 = _2123.x;
                    _1751 = (1.0f + ((sin((plane.y + (lerp(lerp(frac(sin(dot(_2117, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_2117 + float2(1.0f, 0.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _2127), lerp(frac(sin(dot(_2117 + float2(0.0f, 1.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_2117 + 1.0f.xx, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _2127), _2123.y) * 0.60000002384185791015625f)) * 55.0f) * 0.070000000298023223876953125f) * _501)) * (1.0f - ((0.300000011920928955078125f * smoothstep(0.02999999932944774627685546875f, 0.0f, abs(frac(plane.x * 3.5f) - 0.5f) - 0.4699999988079071044921875f)) * _501));
                }
                else
                {
                    if (finish == 1)
                    {
                        float2 _1814 = plane * 3.0f;
                        float2 _2072 = floor(_1814);
                        float2 _2073 = frac(_1814);
                        float2 _2078 = (_2073 * _2073) * (3.0f.xx - (_2073 * 2.0f));
                        float _2082 = _2078.x;
                        _1751 = (1.0f + ((sin(plane.x * 26.0f) * 0.0900000035762786865234375f) * _501)) * (1.0f + ((lerp(lerp(frac(sin(dot(_2072, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_2072 + float2(1.0f, 0.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _2082), lerp(frac(sin(dot(_2072 + float2(0.0f, 1.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_2072 + 1.0f.xx, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _2082), _2078.y) - 0.5f) * 0.119999997317790985107421875f));
                    }
                    else
                    {
                        if (finish == 3)
                        {
                            float2 _1800 = plane * 2.5f;
                            float2 _2027 = floor(_1800);
                            float2 _2028 = frac(_1800);
                            float2 _2033 = (_2028 * _2028) * (3.0f.xx - (_2028 * 2.0f));
                            float _2037 = _2033.x;
                            _1751 = (1.0f + (((sin(plane.x * 140.0f) * sin(plane.y * 140.0f)) * 0.0599999986588954925537109375f) * _501)) * (1.0f + ((lerp(lerp(frac(sin(dot(_2027, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_2027 + float2(1.0f, 0.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _2037), lerp(frac(sin(dot(_2027 + float2(0.0f, 1.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_2027 + 1.0f.xx, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _2037), _2033.y) - 0.5f) * 0.119999997317790985107421875f));
                        }
                        else
                        {
                            if (finish == 7)
                            {
                                float2 _1783 = float2(plane.x * 6.0f, plane.y * 0.800000011920928955078125f);
                                float2 _1982 = floor(_1783);
                                float2 _1983 = frac(_1783);
                                float2 _1988 = (_1983 * _1983) * (3.0f.xx - (_1983 * 2.0f));
                                float _1992 = _1988.x;
                                _1751 = 1.0f + ((lerp(lerp(frac(sin(dot(_1982, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_1982 + float2(1.0f, 0.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _1992), lerp(frac(sin(dot(_1982 + float2(0.0f, 1.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_1982 + 1.0f.xx, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _1992), _1988.y) - 0.5f) * 0.300000011920928955078125f);
                            }
                            else
                            {
                                if (finish == 8)
                                {
                                    float2 _1771 = plane * 9.0f;
                                    float2 _1937 = floor(_1771);
                                    float2 _1938 = frac(_1771);
                                    float2 _1943 = (_1938 * _1938) * (3.0f.xx - (_1938 * 2.0f));
                                    float _1947 = _1943.x;
                                    _1751 = 1.0f - ((0.100000001490116119384765625f * smoothstep(0.699999988079071044921875f, 0.89999997615814208984375f, lerp(lerp(frac(sin(dot(_1937, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_1937 + float2(1.0f, 0.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _1947), lerp(frac(sin(dot(_1937 + float2(0.0f, 1.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_1937 + 1.0f.xx, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _1947), _1943.y))) * _501);
                                }
                                else
                                {
                                    _1751 = 1.0f;
                                }
                            }
                        }
                    }
                }
                _1752 = 1.0f.xxx;
            }
        }
        bool _1753;
        if (finish != 4)
        {
            _1753 = finish != 10;
        }
        else
        {
            _1753 = false;
        }
        if (_1753)
        {
            float2 _1916 = float2(plane.x * 2.599999904632568359375f, input_worldPosition.y * 0.2199999988079071044921875f);
            float2 _2477 = floor(_1916);
            float2 _2478 = frac(_1916);
            float2 _2483 = (_2478 * _2478) * (3.0f.xx - (_2478 * 2.0f));
            float _2487 = _2483.x;
            _1751 = (_1751 * (1.0f - (((0.1599999964237213134765625f * smoothstep(0.449999988079071044921875f, 0.85000002384185791015625f, lerp(lerp(frac(sin(dot(_2477, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_2477 + float2(1.0f, 0.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _2487), lerp(frac(sin(dot(_2477 + float2(0.0f, 1.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_2477 + 1.0f.xx, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _2487), _2483.y))) * _504) * (0.5f + wear)))) * (1.0f - ((0.2199999988079071044921875f * _504) * smoothstep(0.699999988079071044921875f, 0.0f, input_worldPosition.y)));
        }
        albedo *= (_1752 * _1751);
    }
    int shadeFinish;
    if (_379)
    {
        shadeFinish = 7;
    }
    else
    {
        shadeFinish = finish;
    }
    float sunBand = 0.0f;
    int i = 0;
    float3 light = draw_environment.data[0].xyz;
    float3 highlight = 0.0f.xxx;
    float lit;
    float shine;
    float _33;
    float3 _2535;
    float _2536;
    float _2593;
    bool _2594;
    int _2595;
    float _2599;
    float2 _2728;
    float _2776;
    bool _2777;
    for (;;)
    {
        if (!(i < int(draw_environment.data[0].w)))
        {
            break;
        }
        int _2539 = 2 * i;
        int _2540 = 4 + _2539;
        bool _2545 = draw_environment.data[_2540].w > 0.0f;
        if (_2545)
        {
            _2535 = draw_environment.data[_2540].xyz - input_worldPosition;
        }
        else
        {
            _2535 = draw_environment.data[_2540].xyz;
        }
        float _2554 = max(length(_2535), 9.9999999747524270787835121154785e-07f);
        float3 direction = _2535 / _2554.xxx;
        if (_2545)
        {
            _2536 = max(1.0f - (_2554 / draw_environment.data[_2540].w), 0.0f);
        }
        else
        {
            _2536 = 1.0f;
        }
        if (dot(draw_spotCones.data[i].xyz, draw_spotCones.data[i].xyz) > 0.0f)
        {
            _2536 *= smoothstep(draw_spotCones.data[i].w, draw_environment.data[5 + _2539].w, dot(-direction, draw_spotCones.data[i].xyz));
        }
        float3 radiance = (draw_environment.data[5 + _2539].xyz * _2536) * _2536;
        float _942 = max(dot(under, direction), 0.0f);
        bool _944 = i == 0;
        if (_944)
        {
            do
            {
                if (draw_shadow.w == 1.0f)
                {
                    _2594 = true;
                }
                else
                {
                    _2594 = draw_shadow.w == 3.0f;
                }
                if (!_2594)
                {
                    _2593 = 1.0f;
                    break;
                }
                float4 _2620 = mul(draw_shadowView, float4(input_worldPosition, 1.0f));
                float _2622 = _2620.w;
                float3 _2624 = _2620.xyz / _2622.xxx;
                if (_2622 <= 0.0f)
                {
                    _2594 = true;
                }
                else
                {
                    float2 _2628 = abs(_2624.xy);
                    _2594 = any(bool2(_2628.x > 1.0f.xx.x, _2628.y > 1.0f.xx.y));
                }
                if (_2594)
                {
                    _2594 = true;
                }
                else
                {
                    _2594 = _2624.z < 0.0f;
                }
                if (_2594)
                {
                    _2594 = true;
                }
                else
                {
                    _2594 = _2624.z > 1.0f;
                }
                if (_2594)
                {
                    _2593 = 1.0f;
                    break;
                }
                float2 _2733 = (_2624.xy * float2(0.5f, -0.5f)) + 0.5f.xx;
                if (draw_options.z > 0.0f)
                {
                    _2728 = float2(_2733.x, 1.0f - _2733.y);
                }
                else
                {
                    _2728 = _2733;
                }
                uint _2752_dummy_parameter;
                uint2 _2752 = spvTextureSize(shadowImage, uint(0), _2752_dummy_parameter);
                float2 _2652 = 1.0f.xx / float2(float(_2752.x), float(_2752.y));
                if (draw_shadow.w == 3.0f)
                {
                    _2595 = 1;
                }
                else
                {
                    _2595 = 0;
                }
                int _2660 = -_2595;
                int _2596 = _2660;
                float _2597 = 0.0f;
                for (;;)
                {
                    if (!(_2596 <= _2595))
                    {
                        break;
                    }
                    int _2598 = _2660;
                    for (;;)
                    {
                        if (!(_2598 <= _2595))
                        {
                            break;
                        }
                        if ((_2624.z - draw_shadow.x) > dot(shadowImage.SampleLevel(_shadowImage_sampler, _2728 + (float2(float(_2598), float(_2596)) * _2652), 0.0f).xyz, float3(1.0f, 0.0039215688593685626983642578125f, 1.5378700481960549950599670410156e-05f)))
                        {
                            _2599 = 1.0f;
                        }
                        else
                        {
                            _2599 = 0.0f;
                        }
                        _2598++;
                        _2597 += _2599;
                        continue;
                    }
                    _2596++;
                    continue;
                }
                float _2716 = _2597;
                if (_2595 == 1)
                {
                    _2597 = 9.0f;
                }
                else
                {
                    _2597 = 1.0f;
                }
                _2593 = 1.0f - ((draw_shadow.y * _2716) / _2597);
                break;
            } while(false);
            lit = _942 * _2593;
        }
        else
        {
            lit = _942;
        }
        do
        {
            if (shadeFinish == 4)
            {
                _2776 = 0.100000001490116119384765625f;
                break;
            }
            if (shadeFinish == 6)
            {
                _2777 = true;
            }
            else
            {
                _2777 = shadeFinish == 3;
            }
            if (_2777)
            {
                _2776 = 0.0350000001490116119384765625f;
                break;
            }
            if (shadeFinish == 5)
            {
                _2777 = true;
            }
            else
            {
                _2777 = shadeFinish == 0;
            }
            if (_2777)
            {
                _2777 = true;
            }
            else
            {
                _2777 = shadeFinish == 8;
            }
            if (_2777)
            {
                _2776 = 0.0199999995529651641845703125f;
                break;
            }
            _2776 = 0.0040000001899898052215576171875f;
            break;
        } while(false);
        float _2774 = (0.62000000476837158203125f * smoothstep(0.07999999821186065673828125f - _2776, 0.07999999821186065673828125f + _2776, lit)) + (0.37999999523162841796875f * smoothstep(0.4199999868869781494140625f - _2776, 0.4199999868869781494140625f + _2776, lit));
        if (_944)
        {
            sunBand = _2774;
        }
        bool _1290 = shadeFinish == 2;
        if (_1290)
        {
            wear = 24.0f;
        }
        else
        {
            wear = 60.0f;
        }
        if (_1290)
        {
            shine = 1.0f;
        }
        else
        {
            if (shadeFinish == 7)
            {
                shine = 0.89999997615814208984375f;
            }
            else
            {
                if (shadeFinish == 8)
                {
                    shine = 0.3499999940395355224609375f;
                }
                else
                {
                    shine = 0.0f;
                }
                shine = ((bare * (1.0f - rust)) * 0.800000011920928955078125f) + shine;
            }
        }
        if (_944)
        {
            _33 = step(0.5f, _2774);
        }
        else
        {
            _33 = 1.0f;
        }
        i++;
        light += (radiance * _2774);
        highlight += (((radiance * step(0.550000011920928955078125f, pow(max(dot(under, normalize(direction + _478)), 0.0f), wear))) * shine) * _33);
        continue;
    }
    float3 _2813;
    do
    {
        if (shadeFinish == 4)
        {
            _2813 = float3(1.15999996662139892578125f, 0.86000001430511474609375f, 0.86000001430511474609375f);
            break;
        }
        if (shadeFinish == 5)
        {
            _2813 = float3(1.08000004291534423828125f, 0.939999997615814208984375f, 0.86000001430511474609375f);
            break;
        }
        if (shadeFinish == 9)
        {
            _2813 = float3(1.03999996185302734375f, 0.89999997615814208984375f, 1.10000002384185791015625f);
            break;
        }
        bool _2814;
        if (shadeFinish == 1)
        {
            _2814 = true;
        }
        else
        {
            _2814 = shadeFinish == 2;
        }
        if (_2814)
        {
            _2813 = float3(0.86000001430511474609375f, 0.959999978542327880859375f, 1.2200000286102294921875f);
            break;
        }
        if (shadeFinish == 3)
        {
            _2813 = float3(0.939999997615814208984375f, 0.87999999523162841796875f, 1.2200000286102294921875f);
            break;
        }
        _2813 = float3(0.89999997615814208984375f, 0.920000016689300537109375f, 1.2000000476837158203125f);
        break;
    } while(false);
    float3 rgb;
    if (finish == 2)
    {
        rgb = (lerp(albedo * float3(0.319999992847442626953125f, 0.300000011920928955078125f, 0.3400000035762786865234375f), albedo * float3(1.25f, 1.2000000476837158203125f, 1.10000002384185791015625f), smoothstep(-0.0500000007450580596923828125f, 0.0500000007450580596923828125f, reflect(-_478, under).y).xxx) * (0.60000002384185791015625f + (0.4000000059604644775390625f * sunBand))) + highlight;
    }
    else
    {
        rgb = ((albedo * light) * lerp(_2813, 1.0f.xxx, sunBand.xxx)) + (highlight * 0.550000011920928955078125f);
    }
    if (finish == 4)
    {
        wear = 1.39999997615814208984375f;
    }
    else
    {
        wear = 1.0f;
    }
    float3 _1473 = rgb;
    float shade = 1.0f - sunBand;
    float2 _2843 = gl_FragCoord.xy * 0.20000000298023223876953125f.xx;
    float _2845 = _2843.x * 0.707099974155426025390625f;
    float _2847 = _2843.y * 0.707099974155426025390625f;
    float3 rgb_1 = (_1473 + ((((float3(1.0f, 0.7799999713897705078125f, 0.449999988079071044921875f) * step(0.449999988079071044921875f, pow(1.0f - max(dot(under, _478), 0.0f), 3.0f))) * 0.180000007152557373046875f) * wear) * sunBand)) * (1.0f - (((0.2800000011920928955078125f * step(length(frac(float2(_2845 - _2847, _2845 + _2847)) - 0.5f.xx), (shade * (0.550000011920928955078125f + (0.60000002384185791015625f * clamp(grime, 0.0f, 1.0f)))) * 0.62000000476837158203125f)) * shade) * (1.0f - glowFactor)));
    if (glowFactor > 0.001000000047497451305389404296875f)
    {
        rgb = lerp(rgb_1, (albedo * (0.550000011920928955078125f + (1.14999997615814208984375f * glowFactor))) + (float3(0.07999999821186065673828125f, 0.070000000298023223876953125f, 0.039999999105930328369140625f) * glowFactor), glowFactor.xxx);
    }
    else
    {
        rgb = rgb_1;
    }
    float3 _2869 = input_worldPosition - draw_environment.data[2].xyz;
    float _2873 = length(_2869);
    float _2881 = (draw_environment.data[1].w * _2873) * exp(clamp((-(input_worldPosition.y - draw_environment.data[3].x)) * draw_environment.data[2].w, -20.0f, 20.0f));
    float3 _2884 = _2869 / max(_2873, 9.9999999747524270787835121154785e-07f).xxx;
    _2919 = false;
    float3 _2920;
    do
    {
        if (draw_environment.data[3].y <= 0.0f)
        {
            _2919 = true;
            _2920 = draw_environment.data[1].xyz;
            break;
        }
        int _2921 = 0;
        float3 _2922;
        for (;;)
        {
            bool _2939_ladder_break = false;
            do
            {
                if (!(_2921 < int(draw_environment.data[0].w)))
                {
                    _2939_ladder_break = true;
                    break;
                }
                int _2950 = 2 * _2921;
                int _2951 = 4 + _2950;
                if (draw_environment.data[_2951].w != 0.0f)
                {
                    break;
                }
                if (length(draw_environment.data[22].xyz) > 0.0f)
                {
                    _2922 = draw_environment.data[22].xyz;
                }
                else
                {
                    _2922 = draw_environment.data[_2951].xyz;
                }
                float _2974 = draw_environment.data[3].z * draw_environment.data[3].z;
                _2919 = true;
                _2920 = draw_environment.data[1].xyz + ((draw_environment.data[5 + _2950].xyz * draw_environment.data[3].y) * ((1.0f - _2974) / pow(max((1.0f + _2974) - ((2.0f * draw_environment.data[3].z) * dot(_2884, normalize(_2922))), 9.9999997473787516355514526367188e-05f), 1.5f)));
                _2939_ladder_break = true;
                break;
            } while(false);
            if (_2939_ladder_break)
            {
                break;
            }
            _2921++;
            continue;
        }
        if (_2919)
        {
            break;
        }
        _2919 = true;
        _2920 = draw_environment.data[1].xyz;
        break;
    } while(false);
    float _2910 = (draw_environment.data[20].w * length(input_worldPosition - draw_environment.data[2].xyz)) * exp(clamp((-(input_worldPosition.y - draw_environment.data[21].x)) * draw_environment.data[21].y, -20.0f, 20.0f));
    entryPointParam_toonFragment = float4(lerp(lerp(rgb, _2920, (1.0f - exp((-_2881) * _2881)).xxx), draw_environment.data[20].xyz, (1.0f - exp((-_2910) * _2910)).xxx), 1.0f);
}

SPIRV_Cross_Output main(SPIRV_Cross_Input stage_input)
{
    gl_FragCoord = stage_input.gl_FragCoord;
    gl_FragCoord.w = 1.0 / gl_FragCoord.w;
    gl_FrontFacing = stage_input.gl_FrontFacing;
    input_worldPosition = stage_input.input_worldPosition;
    input_vertexColor = stage_input.input_vertexColor;
    input_texcoord = stage_input.input_texcoord;
    input_worldNormal = stage_input.input_worldNormal;
    frag_main();
    SPIRV_Cross_Output stage_output;
    stage_output.entryPointParam_toonFragment = entryPointParam_toonFragment;
    return stage_output;
}
