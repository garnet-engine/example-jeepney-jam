#include <metal_stdlib>
#include <simd/simd.h>

using namespace metal;

struct ToonParameters_std140
{
    float wear;
    int finish;
    int perVertex;
};

struct _Array_std140_matrix_float_4_4_32
{
    float4x4 data[32];
};

struct _Array_std140_vector_float_4_23
{
    float4 data[23];
};

struct _Array_std140_matrix_float_4_4_128
{
    float4x4 data[128];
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

struct Draw3D_std140
{
    float4x4 viewProjection;
    _Array_std140_matrix_float_4_4_32 models;
    float4 tint;
    float4 material;
    float4 attributes;
    float4 uvU;
    float4 uvV;
    _Array_std140_vector_float_4_23 environment;
    float4 options;
    float4x4 shadowView;
    float4 shadow;
    _Array_std140_matrix_float_4_4_128 joints;
    float4 physical;
    float4 emission;
    float4 mapFlags;
    _Array_std140_vector_float_4_6 diffuseProbe;
    _Array_std140_vector_float_4_8 spotCones;
    _Array_std140_vector_float_4_48 boundShadow;
    float4 outline;
    float4 clipPlane;
    float4x4 inverseViewProjection;
    float4 sceneDepthParams;
    _Array_std140_vector_float_4_15 cascadeShadow;
    _Array_std140_vector_float_4_2 sceneEnv;
    float4 lightmap;
    float4 lightmapRect;
    float4x4 previousViewProjection;
    float4x4 previousModel;
    float4 probeBoundsMin;
    float4 probeBoundsMax;
    float4 probeGrid;
    float4 clusterParams;
    float4 reflectionBoundsMin;
    float4 reflectionBoundsMax;
    float4 reflectionOrigin;
    _Array_std140_vector_float_4_2 morphWeights;
    float4 morphParams;
    float4 clusterGridParams;
    float4 clusterDepthParams;
    float4 clusterViewZ;
    float4 instanceParams;
};

struct toonFragment_out
{
    float4 entryPointParam_toonFragment [[color(0)]];
};

struct toonFragment_in
{
    float3 input_worldPosition [[user(locn0)]];
    float3 input_worldNormal [[user(locn1)]];
    float2 input_texcoord [[user(locn2)]];
    float4 input_vertexColor [[user(locn3)]];
};

fragment toonFragment_out toonFragment(toonFragment_in in [[stage_in]], constant Draw3D_std140& draw [[buffer(2)]], constant ToonParameters_std140& parameters [[buffer(9)]], texture2d<float> base [[texture(0)]], texture2d<float> shadowImage [[texture(1)]], sampler baseSmplr [[sampler(0)]], sampler shadowImageSmplr [[sampler(1)]], bool gl_FrontFacing [[front_facing]], float4 gl_FragCoord [[position]])
{
    bool _2919 = false;
    toonFragment_out out = {};
    float wear;
    int finish;
    float3 albedo;
    if (parameters.perVertex != 0)
    {
        int code = int(in.input_vertexColor.w * 64.0);
        int finish_1 = code / 5;
        wear = float(code - (finish_1 * 5)) * 0.25;
        finish = finish_1;
        albedo = in.input_vertexColor.xyz;
    }
    else
    {
        wear = parameters.wear;
        finish = parameters.finish;
        albedo = draw.tint.xyz;
    }
    float4 _sampled = base.sample(baseSmplr, in.input_texcoord);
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
        float _246 = 0.20000000298023223876953125 * wear;
        float chip = smoothstep(0.86000001430511474609375 - _246, 0.87999999523162841796875 - _246, _sampled.x) * step(0.00999999977648258209228515625, wear);
        if (finish == 5)
        {
            under = albedo * 0.550000011920928955078125;
        }
        else
        {
            if (finish == 8)
            {
                under = albedo * 1.25;
            }
            else
            {
                under = float3(0.579999983310699462890625, 0.60000002384185791015625, 0.579999983310699462890625);
            }
        }
        if (_226)
        {
            rust = chip;
        }
        else
        {
            rust = 0.0;
        }
        if (_226)
        {
            bare = (smoothstep(0.62000000476837158203125, 0.7799999713897705078125, _sampled.y) * wear) * (0.4000000059604644775390625 + chip);
        }
        else
        {
            bare = 0.0;
        }
        float _305 = rust;
        rust = bare;
        bare = _305;
        albedo = mix(albedo, under, float3(chip));
    }
    else
    {
        if (finish == 1)
        {
            rust = smoothstep(0.550000011920928955078125, 0.75, _sampled.y) * wear;
            bare = 1.0;
        }
        else
        {
            if (finish == 6)
            {
                float _327 = 0.180000007152557373046875 * wear;
                albedo = mix(albedo, albedo * float3(0.7799999713897705078125, 0.7599999904632568359375, 0.7200000286102294921875), float3(smoothstep(0.839999973773956298828125 - _327, 0.86000001430511474609375 - _327, _sampled.x)));
            }
            else
            {
                if (finish == 2)
                {
                    albedo = mix(albedo, albedo * float3(1.0499999523162841796875, 1.0, 0.85000002384185791015625), float3(_sampled.y * 0.5));
                }
            }
            rust = 0.0;
            bare = 0.0;
        }
    }
    float _377 = fast::clamp(draw.sceneEnv.data[0].w, 0.0, 1.0);
    bool _379 = finish == 10;
    float glowFactor;
    if (_379)
    {
        if (wear <= 0.100000001490116119384765625)
        {
            glowFactor = 1.0;
        }
        else
        {
            if (wear <= 0.3499999940395355224609375)
            {
                glowFactor = smoothstep(0.0500000007450580596923828125, 0.550000011920928955078125, _377);
            }
            else
            {
                glowFactor = smoothstep(0.1500000059604644775390625 + (wear * 0.25), 0.7200000286102294921875, _377);
            }
        }
    }
    else
    {
        glowFactor = 0.0;
    }
    bool _409 = finish != 10;
    if (_409)
    {
        float3 _415 = albedo;
        float3 albedo_1 = mix(_415, float3(0.4799999892711639404296875, 0.20000000298023223876953125, 0.07999999821186065673828125), float3(fast::clamp(rust, 0.0, 1.0) * 0.85000002384185791015625)) * (1.0 - (0.300000011920928955078125 * fast::clamp(grime, 0.0, 1.0)));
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
            albedo = mix(albedo_1, albedo_1 * 0.550000011920928955078125, float3(smoothstep(0.86000001430511474609375, 0.89999997615814208984375, _sampled.w) * wear));
        }
        else
        {
            albedo = albedo_1;
        }
    }
    float3 _454 = fast::normalize(in.input_worldNormal);
    if (!gl_FrontFacing)
    {
        under = -_454;
    }
    else
    {
        under = _454;
    }
    float3 _477 = draw.environment.data[2].xyz - in.input_worldPosition;
    float3 _478 = fast::normalize(_477);
    if (_409)
    {
        float3 _481 = abs(under);
        float _482 = _481.y;
        float2 plane;
        if (_482 > 0.699999988079071044921875)
        {
            plane = in.input_worldPosition.xz;
        }
        else
        {
            if (_481.x > _481.z)
            {
                plane = in.input_worldPosition.zy;
            }
            else
            {
                plane = in.input_worldPosition.xy;
            }
        }
        float _501 = smoothstep(28.0, 6.0, length(_477));
        float _504 = smoothstep(0.60000002384185791015625, 0.20000000298023223876953125, _482);
        float _1751;
        float3 _1752;
        if (finish == 6)
        {
            float2 _1864 = plane * 22.0;
            float2 _2252 = floor(_1864);
            float2 _2253 = fract(_1864);
            float2 _2258 = (_2253 * _2253) * (float2(3.0) - (_2253 * 2.0));
            float _2262 = _2258.x;
            float2 _1872 = (plane * 0.699999988079071044921875) + float2(4.0);
            float2 _2297 = floor(_1872);
            float2 _2298 = fract(_1872);
            float2 _2303 = (_2298 * _2298) * (float2(3.0) - (_2298 * 2.0));
            float _2307 = _2303.x;
            float2 _1881 = floor(plane * 1.60000002384185791015625) + float2(11.0);
            float2 _2342 = floor(_1881);
            float2 _2343 = fract(_1881);
            float2 _2348 = (_2343 * _2343) * (float2(3.0) - (_2343 * 2.0));
            float _2352 = _2348.x;
            float2 _1889 = (plane * 1.39999997615814208984375) + float2(7.0);
            float2 _2387 = floor(_1889);
            float2 _2388 = fract(_1889);
            float2 _2393 = (_2388 * _2388) * (float2(3.0) - (_2388 * 2.0));
            float _2397 = _2393.x;
            float2 _1896 = (plane * 0.3499999940395355224609375) + float2(2.0);
            float2 _2432 = floor(_1896);
            float2 _2433 = fract(_1896);
            float2 _2438 = (_2433 * _2433) * (float2(3.0) - (_2433 * 2.0));
            float _2442 = _2438.x;
            float _1903 = (((1.0 + (((mix(mix(fract(sin(dot(_2252, float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_2252 + float2(1.0, 0.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _2262), mix(fract(sin(dot(_2252 + float2(0.0, 1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_2252 + float2(1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _2262), _2258.y) - 0.5) * 0.14000000059604644775390625) * _501)) * (1.0 + ((mix(mix(fract(sin(dot(_2297, float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_2297 + float2(1.0, 0.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _2307), mix(fract(sin(dot(_2297 + float2(0.0, 1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_2297 + float2(1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _2307), _2303.y) - 0.5) * 0.2199999988079071044921875))) * (1.0 - (0.070000000298023223876953125 * step(0.680000007152557373046875, mix(mix(fract(sin(dot(_2342, float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_2342 + float2(1.0, 0.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _2352), mix(fract(sin(dot(_2342 + float2(0.0, 1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_2342 + float2(1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _2352), _2348.y))))) * (1.0 - ((0.37999999523162841796875 * (smoothstep(0.017999999225139617919921875, 0.0, abs(mix(mix(fract(sin(dot(_2387, float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_2387 + float2(1.0, 0.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _2397), mix(fract(sin(dot(_2387 + float2(0.0, 1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_2387 + float2(1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _2397), _2393.y) - 0.5)) * step(0.550000011920928955078125, mix(mix(fract(sin(dot(_2432, float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_2432 + float2(1.0, 0.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _2442), mix(fract(sin(dot(_2432 + float2(0.0, 1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_2432 + float2(1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _2442), _2438.y)))) * _501));
            _1752 = float3(1.0);
            _1751 = _1903;
        }
        else
        {
            if (finish == 0)
            {
                float2 _1849 = float2(plane.x * 2.0, plane.y * 18.0);
                float2 _2162 = floor(_1849);
                float2 _2163 = fract(_1849);
                float2 _2168 = (_2163 * _2163) * (float2(3.0) - (_2163 * 2.0));
                float _2172 = _2168.x;
                float2 _1857 = (plane * 0.89999997615814208984375) + float2(3.0);
                float2 _2207 = floor(_1857);
                float2 _2208 = fract(_1857);
                float2 _2213 = (_2208 * _2208) * (float2(3.0) - (_2208 * 2.0));
                float _2217 = _2213.x;
                _1752 = mix(float3(1.0), float3(1.059999942779541015625, 1.03999996185302734375, 0.980000019073486328125), float3(smoothstep(0.550000011920928955078125, 0.800000011920928955078125, mix(mix(fract(sin(dot(_2207, float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_2207 + float2(1.0, 0.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _2217), mix(fract(sin(dot(_2207 + float2(0.0, 1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_2207 + float2(1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _2217), _2213.y))));
                _1751 = 1.0 + (((mix(mix(fract(sin(dot(_2162, float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_2162 + float2(1.0, 0.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _2172), mix(fract(sin(dot(_2162 + float2(0.0, 1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_2162 + float2(1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _2172), _2168.y) - 0.5) * 0.100000001490116119384765625) * _501);
            }
            else
            {
                if (finish == 5)
                {
                    float2 _1823 = plane * float2(0.800000011920928955078125, 4.0);
                    float2 _2117 = floor(_1823);
                    float2 _2118 = fract(_1823);
                    float2 _2123 = (_2118 * _2118) * (float2(3.0) - (_2118 * 2.0));
                    float _2127 = _2123.x;
                    _1751 = (1.0 + ((sin((plane.y + (mix(mix(fract(sin(dot(_2117, float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_2117 + float2(1.0, 0.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _2127), mix(fract(sin(dot(_2117 + float2(0.0, 1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_2117 + float2(1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _2127), _2123.y) * 0.60000002384185791015625)) * 55.0) * 0.070000000298023223876953125) * _501)) * (1.0 - ((0.300000011920928955078125 * smoothstep(0.02999999932944774627685546875, 0.0, abs(fract(plane.x * 3.5) - 0.5) - 0.4699999988079071044921875)) * _501));
                }
                else
                {
                    if (finish == 1)
                    {
                        float2 _1814 = plane * 3.0;
                        float2 _2072 = floor(_1814);
                        float2 _2073 = fract(_1814);
                        float2 _2078 = (_2073 * _2073) * (float2(3.0) - (_2073 * 2.0));
                        float _2082 = _2078.x;
                        _1751 = (1.0 + ((sin(plane.x * 26.0) * 0.0900000035762786865234375) * _501)) * (1.0 + ((mix(mix(fract(sin(dot(_2072, float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_2072 + float2(1.0, 0.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _2082), mix(fract(sin(dot(_2072 + float2(0.0, 1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_2072 + float2(1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _2082), _2078.y) - 0.5) * 0.119999997317790985107421875));
                    }
                    else
                    {
                        if (finish == 3)
                        {
                            float2 _1800 = plane * 2.5;
                            float2 _2027 = floor(_1800);
                            float2 _2028 = fract(_1800);
                            float2 _2033 = (_2028 * _2028) * (float2(3.0) - (_2028 * 2.0));
                            float _2037 = _2033.x;
                            _1751 = (1.0 + (((sin(plane.x * 140.0) * sin(plane.y * 140.0)) * 0.0599999986588954925537109375) * _501)) * (1.0 + ((mix(mix(fract(sin(dot(_2027, float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_2027 + float2(1.0, 0.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _2037), mix(fract(sin(dot(_2027 + float2(0.0, 1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_2027 + float2(1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _2037), _2033.y) - 0.5) * 0.119999997317790985107421875));
                        }
                        else
                        {
                            if (finish == 7)
                            {
                                float2 _1783 = float2(plane.x * 6.0, plane.y * 0.800000011920928955078125);
                                float2 _1982 = floor(_1783);
                                float2 _1983 = fract(_1783);
                                float2 _1988 = (_1983 * _1983) * (float2(3.0) - (_1983 * 2.0));
                                float _1992 = _1988.x;
                                _1751 = 1.0 + ((mix(mix(fract(sin(dot(_1982, float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_1982 + float2(1.0, 0.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _1992), mix(fract(sin(dot(_1982 + float2(0.0, 1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_1982 + float2(1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _1992), _1988.y) - 0.5) * 0.300000011920928955078125);
                            }
                            else
                            {
                                if (finish == 8)
                                {
                                    float2 _1771 = plane * 9.0;
                                    float2 _1937 = floor(_1771);
                                    float2 _1938 = fract(_1771);
                                    float2 _1943 = (_1938 * _1938) * (float2(3.0) - (_1938 * 2.0));
                                    float _1947 = _1943.x;
                                    _1751 = 1.0 - ((0.100000001490116119384765625 * smoothstep(0.699999988079071044921875, 0.89999997615814208984375, mix(mix(fract(sin(dot(_1937, float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_1937 + float2(1.0, 0.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _1947), mix(fract(sin(dot(_1937 + float2(0.0, 1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_1937 + float2(1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _1947), _1943.y))) * _501);
                                }
                                else
                                {
                                    _1751 = 1.0;
                                }
                            }
                        }
                    }
                }
                _1752 = float3(1.0);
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
            float2 _1916 = float2(plane.x * 2.599999904632568359375, in.input_worldPosition.y * 0.2199999988079071044921875);
            float2 _2477 = floor(_1916);
            float2 _2478 = fract(_1916);
            float2 _2483 = (_2478 * _2478) * (float2(3.0) - (_2478 * 2.0));
            float _2487 = _2483.x;
            _1751 = (_1751 * (1.0 - (((0.1599999964237213134765625 * smoothstep(0.449999988079071044921875, 0.85000002384185791015625, mix(mix(fract(sin(dot(_2477, float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_2477 + float2(1.0, 0.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _2487), mix(fract(sin(dot(_2477 + float2(0.0, 1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_2477 + float2(1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _2487), _2483.y))) * _504) * (0.5 + wear)))) * (1.0 - ((0.2199999988079071044921875 * _504) * smoothstep(0.699999988079071044921875, 0.0, in.input_worldPosition.y)));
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
    float sunBand = 0.0;
    int i = 0;
    float3 light = draw.environment.data[0].xyz;
    float3 highlight = float3(0.0);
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
        if (!(i < int(draw.environment.data[0].w)))
        {
            break;
        }
        int _2539 = 2 * i;
        int _2540 = 4 + _2539;
        bool _2545 = draw.environment.data[_2540].w > 0.0;
        if (_2545)
        {
            _2535 = draw.environment.data[_2540].xyz - in.input_worldPosition;
        }
        else
        {
            _2535 = draw.environment.data[_2540].xyz;
        }
        float _2554 = precise::max(length(_2535), 9.9999999747524270787835121154785e-07);
        float3 direction = _2535 / float3(_2554);
        if (_2545)
        {
            _2536 = precise::max(1.0 - (_2554 / draw.environment.data[_2540].w), 0.0);
        }
        else
        {
            _2536 = 1.0;
        }
        if (dot(draw.spotCones.data[i].xyz, draw.spotCones.data[i].xyz) > 0.0)
        {
            _2536 *= smoothstep(draw.spotCones.data[i].w, draw.environment.data[5 + _2539].w, dot(-direction, draw.spotCones.data[i].xyz));
        }
        float3 radiance = (draw.environment.data[5 + _2539].xyz * _2536) * _2536;
        float _942 = precise::max(dot(under, direction), 0.0);
        bool _944 = i == 0;
        if (_944)
        {
            do
            {
                if (draw.shadow.w == 1.0)
                {
                    _2594 = true;
                }
                else
                {
                    _2594 = draw.shadow.w == 3.0;
                }
                if (!_2594)
                {
                    _2593 = 1.0;
                    break;
                }
                float4 _2620 = draw.shadowView * float4(in.input_worldPosition, 1.0);
                float _2622 = _2620.w;
                float3 _2624 = _2620.xyz / float3(_2622);
                if (_2622 <= 0.0)
                {
                    _2594 = true;
                }
                else
                {
                    _2594 = any(abs(_2624.xy) > float2(1.0));
                }
                if (_2594)
                {
                    _2594 = true;
                }
                else
                {
                    _2594 = _2624.z < 0.0;
                }
                if (_2594)
                {
                    _2594 = true;
                }
                else
                {
                    _2594 = _2624.z > 1.0;
                }
                if (_2594)
                {
                    _2593 = 1.0;
                    break;
                }
                float2 _2733 = (_2624.xy * float2(0.5, -0.5)) + float2(0.5);
                if (draw.options.z > 0.0)
                {
                    _2728 = float2(_2733.x, 1.0 - _2733.y);
                }
                else
                {
                    _2728 = _2733;
                }
                uint2 _2752 = uint2(shadowImage.get_width(), shadowImage.get_height());
                float2 _2652 = float2(1.0) / float2(float(_2752.x), float(_2752.y));
                if (draw.shadow.w == 3.0)
                {
                    _2595 = 1;
                }
                else
                {
                    _2595 = 0;
                }
                int _2660 = -_2595;
                int _2596 = _2660;
                float _2597 = 0.0;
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
                        if ((_2624.z - draw.shadow.x) > dot(shadowImage.sample(shadowImageSmplr, (_2728 + (float2(float(_2598), float(_2596)) * _2652)), level(0.0)).xyz, float3(1.0, 0.0039215688593685626983642578125, 1.5378700481960549950599670410156e-05)))
                        {
                            _2599 = 1.0;
                        }
                        else
                        {
                            _2599 = 0.0;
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
                    _2597 = 9.0;
                }
                else
                {
                    _2597 = 1.0;
                }
                _2593 = 1.0 - ((draw.shadow.y * _2716) / _2597);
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
                _2776 = 0.100000001490116119384765625;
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
                _2776 = 0.0350000001490116119384765625;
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
                _2776 = 0.0199999995529651641845703125;
                break;
            }
            _2776 = 0.0040000001899898052215576171875;
            break;
        } while(false);
        float _2774 = (0.62000000476837158203125 * smoothstep(0.07999999821186065673828125 - _2776, 0.07999999821186065673828125 + _2776, lit)) + (0.37999999523162841796875 * smoothstep(0.4199999868869781494140625 - _2776, 0.4199999868869781494140625 + _2776, lit));
        if (_944)
        {
            sunBand = _2774;
        }
        bool _1290 = shadeFinish == 2;
        if (_1290)
        {
            wear = 24.0;
        }
        else
        {
            wear = 60.0;
        }
        if (_1290)
        {
            shine = 1.0;
        }
        else
        {
            if (shadeFinish == 7)
            {
                shine = 0.89999997615814208984375;
            }
            else
            {
                if (shadeFinish == 8)
                {
                    shine = 0.3499999940395355224609375;
                }
                else
                {
                    shine = 0.0;
                }
                shine = ((bare * (1.0 - rust)) * 0.800000011920928955078125) + shine;
            }
        }
        if (_944)
        {
            _33 = step(0.5, _2774);
        }
        else
        {
            _33 = 1.0;
        }
        i++;
        light += (radiance * _2774);
        highlight += (((radiance * step(0.550000011920928955078125, powr(precise::max(dot(under, fast::normalize(direction + _478)), 0.0), wear))) * shine) * _33);
        continue;
    }
    float3 _2813;
    do
    {
        if (shadeFinish == 4)
        {
            _2813 = float3(1.15999996662139892578125, 0.86000001430511474609375, 0.86000001430511474609375);
            break;
        }
        if (shadeFinish == 5)
        {
            _2813 = float3(1.08000004291534423828125, 0.939999997615814208984375, 0.86000001430511474609375);
            break;
        }
        if (shadeFinish == 9)
        {
            _2813 = float3(1.03999996185302734375, 0.89999997615814208984375, 1.10000002384185791015625);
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
            _2813 = float3(0.86000001430511474609375, 0.959999978542327880859375, 1.2200000286102294921875);
            break;
        }
        if (shadeFinish == 3)
        {
            _2813 = float3(0.939999997615814208984375, 0.87999999523162841796875, 1.2200000286102294921875);
            break;
        }
        _2813 = float3(0.89999997615814208984375, 0.920000016689300537109375, 1.2000000476837158203125);
        break;
    } while(false);
    float3 rgb;
    if (finish == 2)
    {
        rgb = (mix(albedo * float3(0.319999992847442626953125, 0.300000011920928955078125, 0.3400000035762786865234375), albedo * float3(1.25, 1.2000000476837158203125, 1.10000002384185791015625), float3(smoothstep(-0.0500000007450580596923828125, 0.0500000007450580596923828125, reflect(-_478, under).y))) * (0.60000002384185791015625 + (0.4000000059604644775390625 * sunBand))) + highlight;
    }
    else
    {
        rgb = ((albedo * light) * mix(_2813, float3(1.0), float3(sunBand))) + (highlight * 0.550000011920928955078125);
    }
    if (finish == 4)
    {
        wear = 1.39999997615814208984375;
    }
    else
    {
        wear = 1.0;
    }
    float3 _1473 = rgb;
    float shade = 1.0 - sunBand;
    float2 _2843 = gl_FragCoord.xy * float2(0.20000000298023223876953125);
    float _2845 = _2843.x * 0.707099974155426025390625;
    float _2847 = _2843.y * 0.707099974155426025390625;
    float3 rgb_1 = (_1473 + ((((float3(1.0, 0.7799999713897705078125, 0.449999988079071044921875) * step(0.449999988079071044921875, powr(1.0 - precise::max(dot(under, _478), 0.0), 3.0))) * 0.180000007152557373046875) * wear) * sunBand)) * (1.0 - (((0.2800000011920928955078125 * step(length(fract(float2(_2845 - _2847, _2845 + _2847)) - float2(0.5)), (shade * (0.550000011920928955078125 + (0.60000002384185791015625 * fast::clamp(grime, 0.0, 1.0)))) * 0.62000000476837158203125)) * shade) * (1.0 - glowFactor)));
    if (glowFactor > 0.001000000047497451305389404296875)
    {
        rgb = mix(rgb_1, (albedo * (0.550000011920928955078125 + (1.14999997615814208984375 * glowFactor))) + (float3(0.07999999821186065673828125, 0.070000000298023223876953125, 0.039999999105930328369140625) * glowFactor), float3(glowFactor));
    }
    else
    {
        rgb = rgb_1;
    }
    float3 _2869 = in.input_worldPosition - draw.environment.data[2].xyz;
    float _2873 = length(_2869);
    float _2881 = (draw.environment.data[1].w * _2873) * exp(fast::clamp((-(in.input_worldPosition.y - draw.environment.data[3].x)) * draw.environment.data[2].w, -20.0, 20.0));
    float3 _2884 = _2869 / float3(precise::max(_2873, 9.9999999747524270787835121154785e-07));
    _2919 = false;
    float3 _2920;
    do
    {
        if (draw.environment.data[3].y <= 0.0)
        {
            _2919 = true;
            _2920 = draw.environment.data[1].xyz;
            break;
        }
        int _2921 = 0;
        float3 _2922;
        for (;;)
        {
            bool _2939_ladder_break = false;
            do
            {
                if (!(_2921 < int(draw.environment.data[0].w)))
                {
                    _2939_ladder_break = true;
                    break;
                }
                int _2950 = 2 * _2921;
                int _2951 = 4 + _2950;
                if (draw.environment.data[_2951].w != 0.0)
                {
                    break;
                }
                if (length(draw.environment.data[22].xyz) > 0.0)
                {
                    _2922 = draw.environment.data[22].xyz;
                }
                else
                {
                    _2922 = draw.environment.data[_2951].xyz;
                }
                float _2974 = draw.environment.data[3].z * draw.environment.data[3].z;
                _2919 = true;
                _2920 = draw.environment.data[1].xyz + ((draw.environment.data[5 + _2950].xyz * draw.environment.data[3].y) * ((1.0 - _2974) / powr(precise::max((1.0 + _2974) - ((2.0 * draw.environment.data[3].z) * dot(_2884, fast::normalize(_2922))), 9.9999997473787516355514526367188e-05), 1.5)));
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
        _2920 = draw.environment.data[1].xyz;
        break;
    } while(false);
    float _2910 = (draw.environment.data[20].w * length(in.input_worldPosition - draw.environment.data[2].xyz)) * exp(fast::clamp((-(in.input_worldPosition.y - draw.environment.data[21].x)) * draw.environment.data[21].y, -20.0, 20.0));
    out.entryPointParam_toonFragment = float4(mix(mix(rgb, _2920, float3(1.0 - exp((-_2881) * _2881))), draw.environment.data[20].xyz, float3(1.0 - exp((-_2910) * _2910))), 1.0);
    return out;
}

