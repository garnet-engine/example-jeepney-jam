#include <metal_stdlib>
#include <simd/simd.h>

using namespace metal;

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

struct SkyParameters_std140
{
    float nightAmount;
    float sunVisibility;
    float clock;
};

struct skyFragment_out
{
    float4 entryPointParam_skyFragment [[color(0)]];
};

struct skyFragment_in
{
    float3 input_worldPosition [[user(locn0)]];
};

fragment skyFragment_out skyFragment(skyFragment_in in [[stage_in]], constant Draw3D_std140& draw [[buffer(2)]], constant SkyParameters_std140& parameters [[buffer(9)]], float4 gl_FragCoord [[position]])
{
    bool _940 = false;
    skyFragment_out out = {};
    float3 _59 = fast::normalize(in.input_worldPosition - draw.environment.data[2].xyz);
    bool _893 = draw.environment.data[4].w > 0.0;
    float3 _883;
    if (_893)
    {
        _883 = draw.environment.data[4].xyz - in.input_worldPosition;
    }
    else
    {
        _883 = draw.environment.data[4].xyz;
    }
    float _902 = precise::max(length(_883), 9.9999999747524270787835121154785e-07);
    float3 sunDir = _883 / float3(_902);
    float _884;
    if (_893)
    {
        _884 = precise::max(1.0 - (_902 / draw.environment.data[4].w), 0.0);
    }
    else
    {
        _884 = 1.0;
    }
    if (dot(draw.spotCones.data[0].xyz, draw.spotCones.data[0].xyz) > 0.0)
    {
        _884 *= smoothstep(draw.spotCones.data[0].w, draw.environment.data[5].w, dot(-sunDir, draw.spotCones.data[0].xyz));
    }
    float3 _939 = (draw.environment.data[5].xyz * _884) * _884;
    _940 = false;
    float3 _941;
    do
    {
        if (draw.environment.data[3].y <= 0.0)
        {
            _940 = true;
            _941 = draw.environment.data[1].xyz;
            break;
        }
        int _942 = 0;
        float3 _943;
        for (;;)
        {
            bool _960_ladder_break = false;
            do
            {
                if (!(_942 < int(draw.environment.data[0].w)))
                {
                    _960_ladder_break = true;
                    break;
                }
                int _971 = 2 * _942;
                int _972 = 4 + _971;
                if (draw.environment.data[_972].w != 0.0)
                {
                    break;
                }
                if (length(draw.environment.data[22].xyz) > 0.0)
                {
                    _943 = draw.environment.data[22].xyz;
                }
                else
                {
                    _943 = draw.environment.data[_972].xyz;
                }
                float _995 = draw.environment.data[3].z * draw.environment.data[3].z;
                _940 = true;
                _941 = draw.environment.data[1].xyz + ((draw.environment.data[5 + _971].xyz * draw.environment.data[3].y) * ((1.0 - _995) / powr(precise::max((1.0 + _995) - ((2.0 * draw.environment.data[3].z) * dot(_59, fast::normalize(_943))), 9.9999997473787516355514526367188e-05), 1.5)));
                _960_ladder_break = true;
                break;
            } while(false);
            if (_960_ladder_break)
            {
                break;
            }
            _942++;
            continue;
        }
        if (_940)
        {
            break;
        }
        _940 = true;
        _941 = draw.environment.data[1].xyz;
        break;
    } while(false);
    float _265 = fast::clamp(parameters.nightAmount, 0.0, 1.0);
    float _268 = fast::clamp(parameters.sunVisibility, 0.0, 1.0);
    float _1030 = fast::clamp(_59.y, 0.0, 1.0);
    float3 _1038 = _939 / float3(precise::max(precise::max(_939.x, _939.y), precise::max(_939.z, 0.001000000047497451305389404296875)));
    float _1040 = smoothstep(0.0, 0.89999997615814208984375, powr(_1030, 0.64999997615814208984375));
    float _1045 = mix(_1040, floor((_1040 * 6.0) + 0.5) * 0.16666667163372039794921875, 0.449999988079071044921875);
    float2 _1317 = gl_FragCoord.xy * float2(0.14285714924335479736328125);
    float _1318 = _1317.x;
    float _1319 = _1317.y;
    float3 _1064 = mix(mix(mix(_941, draw.tint.xyz, float3(_1045)), _941 * float3(0.89999997615814208984375, 0.839999973773956298828125, 0.7599999904632568359375), float3(((smoothstep(0.0, 0.0350000001490116119384765625, _1030) * smoothstep(0.20000000298023223876953125, 0.0500000007450580596923828125, _1030)) * (1.0 - (_265 * 0.699999988079071044921875))) * 0.449999988079071044921875)), draw.tint.xyz * 0.800000011920928955078125, float3(step(length(fract(float2(_1318 - _1319, _1318 + _1319) * 0.707099974155426025390625) - float2(0.5)), 0.62000000476837158203125 * sqrt(fast::clamp(smoothstep(0.3499999940395355224609375, 1.0, _1045) * 0.449999988079071044921875, 0.0, 1.0))) * 0.4000000059604644775390625));
    bool _1023;
    if (_265 > 0.0199999995529651641845703125)
    {
        _1023 = _1030 > 0.039999999105930328369140625;
    }
    else
    {
        _1023 = false;
    }
    float3 _1024;
    if (_1023)
    {
        float2 _1080 = (_59.xz / float2(_1030 + 0.2199999988079071044921875)) * 34.0;
        float2 _1081 = floor(_1080);
        float _1337 = fract(sin(dot(_1081, float2(127.09999847412109375, 311.70001220703125))) * 43758.546875);
        if (_1337 > 0.944999992847442626953125)
        {
            if (_1337 > 0.980000019073486328125)
            {
                _1024 = float3(1.0, 0.939999997615814208984375, 0.7599999904632568359375);
            }
            else
            {
                _1024 = float3(0.87999999523162841796875, 0.939999997615814208984375, 1.0);
            }
            _1024 = _1064 + ((_1024 * (((1.0 - smoothstep(0.02999999932944774627685546875, 0.10999999940395355224609375, length((fract(_1080) - float2(0.5)) - ((float2(fract(sin(dot(_1081 + float2(7.099999904632568359375), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_1081 + float2(19.299999237060546875), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875)) - float2(0.5)) * 0.550000011920928955078125)))) * (smoothstep(0.1500000059604644775390625, 0.819999992847442626953125, _265) * smoothstep(0.039999999105930328369140625, 0.2199999988079071044921875, _1030))) * (0.64999997615814208984375 + (0.3499999940395355224609375 * sin((parameters.clock * (1.7999999523162841796875 + (_1337 * 3.0))) + (_1337 * 40.0)))))) * 1.14999997615814208984375);
        }
        else
        {
            _1024 = _1064;
        }
        float _1123 = dot(_59, fast::normalize(float3(0.36000001430511474609375, 0.660000026226043701171875, 0.560000002384185791015625)));
        float _1124 = smoothstep(0.119999997317790985107421875, 0.7200000286102294921875, _265);
        float _1125 = smoothstep(0.89999997615814208984375, 0.995999991893768310546875, _1123);
        _1024 = mix(mix(_1024 + ((((float3(0.579999983310699462890625, 0.7200000286102294921875, 1.0) * _1125) * _1125) * 0.449999988079071044921875) * _1124), float3(0.07999999821186065673828125, 0.0900000035762786865234375, 0.1599999964237213134765625), float3(smoothstep(0.995999991893768310546875, 0.996699988842010498046875, _1123) * _1124)), float3(0.959999978542327880859375, 0.9700000286102294921875, 1.0), float3(smoothstep(0.99720001220703125, 0.9976999759674072265625, _1123) * _1124));
    }
    else
    {
        _1024 = _1064;
    }
    if (_268 > 0.00999999977648258209228515625)
    {
        float _1143 = dot(_59, sunDir);
        float _1144 = smoothstep(0.699999988079071044921875, 1.0, _1143);
        float3 _1153 = mix(_1024, mix(_1024, _1038, float3(0.550000011920928955078125)) + float3(0.07999999821186065673828125), float3(((_1144 * _1144) * 0.75) * _268));
        float3 _1154 = cross(sunDir, float3(0.0, 1.0, 0.0));
        float3 _1158 = _1154 / float3(precise::max(length(_1154), 9.9999997473787516355514526367188e-05));
        float _1160 = dot(_59, _1158);
        float _1161 = dot(_59, cross(_1158, sunDir));
        float _1166 = _1160 / ((abs(_1160) + abs(_1161)) + 9.9999997473787516355514526367188e-06);
        float _1025;
        if (_1161 >= 0.0)
        {
            _1025 = 1.0 - _1166;
        }
        else
        {
            _1025 = 3.0 + _1166;
        }
        _1024 = mix(mix(mix(_1153, _1153 + (_1038 * 0.14000000059604644775390625), float3(((step(0.5, fract((_1025 * 5.0) + (parameters.clock * 0.0040000001899898052215576171875))) * smoothstep(0.819999992847442626953125, 0.98500001430511474609375, _1143)) * smoothstep(0.99849998950958251953125, 0.992999970912933349609375, _1143)) * _268)), float3(0.070000000298023223876953125, 0.0500000007450580596923828125, 0.0900000035762786865234375), float3(smoothstep(0.995500028133392333984375, 0.996200025081634521484375, _1143) * _268)), mix(float3(1.0, 0.980000019073486328125, 0.85000002384185791015625), _1038, float3(0.25)), float3(smoothstep(0.996900022029876708984375, 0.997399985790252685546875, _1143) * _268));
    }
    float _1198 = smoothstep(0.004999999888241291046142578125, 0.119999997317790985107421875, _1030);
    float2 _1200 = _59.xz;
    float2 _1211 = ((_1200 / float2(_1030 + 0.07999999821186065673828125)) * 1.5) + float2(parameters.clock * 0.02999999932944774627685546875, parameters.clock * 0.01200000010430812835693359375);
    float2 _1213 = (_1211 * 0.300000011920928955078125) + float2(11.0, 3.0);
    float2 _1352 = floor(_1213);
    float2 _1353 = fract(_1213);
    float2 _1358 = (_1353 * _1353) * (float2(3.0) - (_1353 * 2.0));
    float _1362 = _1358.x;
    float _1220 = (0.560000002384185791015625 - (0.039999999105930328369140625 * _1198)) + (0.119999997317790985107421875 * (1.0 - smoothstep(0.300000011920928955078125, 0.64999997615814208984375, mix(mix(fract(sin(dot(_1352, float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_1352 + float2(1.0, 0.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _1362), mix(fract(sin(dot(_1352 + float2(0.0, 1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_1352 + float2(1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _1362), _1358.y))));
    float2 _1395 = _1211;
    int _1396 = 0;
    float _1397 = 0.550000011920928955078125;
    float _1398 = 0.0;
    for (;;)
    {
        if (!(_1396 < 4))
        {
            break;
        }
        float2 _1409 = _1395;
        float2 _1438 = floor(_1409);
        float2 _1439 = fract(_1409);
        float2 _1444 = (_1439 * _1439) * (float2(3.0) - (_1439 * 2.0));
        float _1448 = _1444.x;
        float _1411 = _1397;
        _1395 = float2((_1409.x * 1.60000002384185791015625) - (_1409.y * 1.2000000476837158203125), (_1409.x * 1.2000000476837158203125) + (_1409.y * 1.60000002384185791015625)) + float2(3.099999904632568359375, 7.69999980926513671875);
        _1396++;
        _1397 = _1411 * 0.4699999988079071044921875;
        _1398 += (_1411 * mix(mix(fract(sin(dot(_1438, float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_1438 + float2(1.0, 0.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _1448), mix(fract(sin(dot(_1438 + float2(0.0, 1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_1438 + float2(1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _1448), _1444.y));
        continue;
    }
    if (_1198 > 0.0)
    {
        _1023 = _1398 > (_1220 - 0.0199999995529651641845703125);
    }
    else
    {
        _1023 = false;
    }
    if (_1023)
    {
        float2 _1481 = _1211 - ((_1200 / float2(precise::max(length(_1200), 0.001000000047497451305389404296875))) * 0.300000011920928955078125);
        int _1482 = 0;
        float _1483 = 0.550000011920928955078125;
        float _1484 = 0.0;
        for (;;)
        {
            if (!(_1482 < 4))
            {
                break;
            }
            float2 _1495 = _1481;
            float2 _1524 = floor(_1495);
            float2 _1525 = fract(_1495);
            float2 _1530 = (_1525 * _1525) * (float2(3.0) - (_1525 * 2.0));
            float _1534 = _1530.x;
            float _1497 = _1483;
            _1481 = float2((_1495.x * 1.60000002384185791015625) - (_1495.y * 1.2000000476837158203125), (_1495.x * 1.2000000476837158203125) + (_1495.y * 1.60000002384185791015625)) + float2(3.099999904632568359375, 7.69999980926513671875);
            _1482++;
            _1483 = _1497 * 0.4699999988079071044921875;
            _1484 += (_1497 * mix(mix(fract(sin(dot(_1524, float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_1524 + float2(1.0, 0.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _1534), mix(fract(sin(dot(_1524 + float2(0.0, 1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_1524 + float2(1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _1534), _1530.y));
            continue;
        }
        float _1233 = _1398 - _1220;
        float _1238 = (0.60000002384185791015625 + ((_1398 - _1484) * 5.0)) + (_1233 * 3.0);
        float3 _1245 = mix(mix(float3(1.0, 1.0, 0.980000019073486328125), _1038, float3(0.1500000059604644775390625)), mix((draw.tint.xyz * 1.60000002384185791015625) + float3(0.14000000059604644775390625, 0.180000007152557373046875, 0.2800000011920928955078125), _941 * 1.10000002384185791015625, float3(0.3499999940395355224609375)), float3(_265));
        float3 _1250 = mix(_1245, mix(draw.tint.xyz, float3(0.5, 0.5, 0.7200000286102294921875) * (1.0 - (0.64999997615814208984375 * _265)), float3(0.4000000059604644775390625)), float3(0.5));
        float3 _1026;
        if (_1238 > 0.62000000476837158203125)
        {
            _1026 = _1245;
        }
        else
        {
            if (_1238 > 0.3400000035762786865234375)
            {
                _1026 = mix(_1245, _1250, float3(0.4000000059604644775390625));
            }
            else
            {
                _1026 = _1250;
            }
        }
        float2 _1570 = gl_FragCoord.xy * float2(0.20000000298023223876953125);
        float _1571 = _1570.x;
        float _1572 = _1570.y;
        float _1269 = 0.017999999225139617919921875 * _1198;
        _1024 = mix(_1024, mix(mix(_1026, _1250 * 0.800000011920928955078125, float3(step(length(fract(float2(_1571 - _1572, _1571 + _1572) * 0.707099974155426025390625) - float2(0.5)), 0.62000000476837158203125 * sqrt(fast::clamp(fast::clamp((0.5 - _1238) * 2.2000000476837158203125, 0.0, 1.0), 0.0, 1.0))) * 0.60000002384185791015625)), float3(0.07999999821186065673828125, 0.070000000298023223876953125, 0.14000000059604644775390625), float3((1.0 - smoothstep(0.01200000010430812835693359375 + _1269, _1269 + 0.017999999225139617919921875, _1233)) * 0.89999997615814208984375)), float3((smoothstep(-0.0040000001899898052215576171875, 0.0040000001899898052215576171875, _1233) * _1198) * (1.0 - (0.2199999988079071044921875 * _265))));
    }
    float _1286 = _1211.x;
    float _1288 = _1211.y;
    float2 _1296 = float2((_1286 * 0.3499999940395355224609375) + (_1288 * 0.20000000298023223876953125), (_1288 * 3.5) - (_1286 * 0.60000002384185791015625)) + float2(40.0);
    float2 _1587 = floor(_1296);
    float2 _1588 = fract(_1296);
    float2 _1593 = (_1588 * _1588) * (float2(3.0) - (_1588 * 2.0));
    float _1597 = _1593.x;
    out.entryPointParam_skyFragment = float4(mix(_1024, mix(_1024, mix(float3(1.0), float3(0.319999992847442626953125, 0.37999999523162841796875, 0.579999983310699462890625), float3(_265)), float3(0.3499999940395355224609375)), float3((((step(0.7799999713897705078125, mix(mix(fract(sin(dot(_1587, float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_1587 + float2(1.0, 0.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _1597), mix(fract(sin(dot(_1587 + float2(0.0, 1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), fract(sin(dot(_1587 + float2(1.0), float2(127.09999847412109375, 311.70001220703125))) * 43758.546875), _1597), _1593.y)) * _1198) * step(_1398, _1220 - 0.0199999995529651641845703125)) * 0.800000011920928955078125) * (1.0 - (0.550000011920928955078125 * _265)))), 1.0);
    return out;
}

