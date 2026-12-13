#include <metal_stdlib>
#include <simd/simd.h>

using namespace metal;

struct HairParameters_std140
{
    float strandHeight;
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

struct hairFragment_out
{
    float4 entryPointParam_hairFragment [[color(0)]];
};

struct hairFragment_in
{
    float3 input_worldPosition [[user(locn0)]];
    float3 input_worldNormal [[user(locn1)]];
    float2 input_texcoord [[user(locn2)]];
    float4 input_vertexColor [[user(locn3)]];
};

fragment hairFragment_out hairFragment(hairFragment_in in [[stage_in]], constant Draw3D_std140& draw [[buffer(2)]], constant HairParameters_std140& parameters [[buffer(9)]], texture2d<float> base [[texture(0)]], texture2d<float> shadowImage [[texture(1)]], sampler baseSmplr [[sampler(0)]], sampler shadowImageSmplr [[sampler(1)]], bool gl_FrontFacing [[front_facing]], float4 gl_FragCoord [[position]])
{
    bool _1503 = false;
    hairFragment_out out = {};
    float4 _sampled = base.sample(baseSmplr, in.input_texcoord);
    float3 _1079 = dfdx(in.input_worldPosition);
    float3 _1086 = dfdy(in.input_worldPosition);
    float2 _1089 = dfdx(in.input_texcoord);
    float2 _1096 = dfdy(in.input_texcoord);
    float2 _1093 = -_1096;
    if (_sampled.w < mix(0.5, 0.20000000298023223876953125, smoothstep(1.5, 6.0, sqrt(precise::max(dot(_1089, _1089), dot(_1093, _1093))) * parameters.strandHeight)))
    {
        discard_fragment();
    }
    float3 _125 = fast::normalize(in.input_worldNormal);
    float3 n;
    if (!gl_FrontFacing)
    {
        n = -_125;
    }
    else
    {
        n = _125;
    }
    float _136 = _1089.x;
    float _139 = _1093.x;
    float sunBand;
    if (((_136 * _1093.y) - (_139 * _1089.y)) < 0.0)
    {
        sunBand = -1.0;
    }
    else
    {
        sunBand = 1.0;
    }
    float3 strand_1 = (((-_1086) * _136) - (_1079 * _139)) * sunBand;
    float3 strand_2 = strand_1 - (n * dot(strand_1, n));
    float3 strand;
    if (dot(strand_2, strand_2) > 9.9999999600419720025001879548654e-13)
    {
        strand = fast::normalize(strand_2);
    }
    else
    {
        strand = fast::normalize(float3(9.9999997473787516355514526367188e-05, -1.0, 0.0) - (n * (-n.y)));
    }
    float3 albedo = (in.input_vertexColor.xyz * (0.699999988079071044921875 + (0.60000002384185791015625 * _sampled.y))) * mix(0.550000011920928955078125, 1.0, smoothstep(0.0, 0.3499999940395355224609375, _sampled.x));
    float3 _241 = fast::normalize(draw.environment.data[2].xyz - in.input_worldPosition);
    float3 _251 = fast::normalize(strand + (n * (((_sampled.z - 0.5) * 0.5) - 0.100000001490116119384765625)));
    sunBand = 0.0;
    int i = 0;
    float3 light = draw.environment.data[0].xyz;
    float3 highlight = float3(0.0);
    float lit;
    float3 _1119;
    float _1120;
    float _1177;
    bool _1178;
    int _1179;
    float _1183;
    float2 _1312;
    float _1360;
    bool _1361;
    for (;;)
    {
        if (!(i < int(draw.environment.data[0].w)))
        {
            break;
        }
        int _1123 = 2 * i;
        int _1124 = 4 + _1123;
        bool _1129 = draw.environment.data[_1124].w > 0.0;
        if (_1129)
        {
            _1119 = draw.environment.data[_1124].xyz - in.input_worldPosition;
        }
        else
        {
            _1119 = draw.environment.data[_1124].xyz;
        }
        float _1138 = precise::max(length(_1119), 9.9999999747524270787835121154785e-07);
        float3 direction = _1119 / float3(_1138);
        if (_1129)
        {
            _1120 = precise::max(1.0 - (_1138 / draw.environment.data[_1124].w), 0.0);
        }
        else
        {
            _1120 = 1.0;
        }
        if (dot(draw.spotCones.data[i].xyz, draw.spotCones.data[i].xyz) > 0.0)
        {
            _1120 *= smoothstep(draw.spotCones.data[i].w, draw.environment.data[5 + _1123].w, dot(-direction, draw.spotCones.data[i].xyz));
        }
        float3 radiance = (draw.environment.data[5 + _1123].xyz * _1120) * _1120;
        float _370 = precise::max(dot(n, direction), 0.0);
        bool _372 = i == 0;
        if (_372)
        {
            do
            {
                if (draw.shadow.w == 1.0)
                {
                    _1178 = true;
                }
                else
                {
                    _1178 = draw.shadow.w == 3.0;
                }
                if (!_1178)
                {
                    _1177 = 1.0;
                    break;
                }
                float4 _1204 = draw.shadowView * float4(in.input_worldPosition, 1.0);
                float _1206 = _1204.w;
                float3 _1208 = _1204.xyz / float3(_1206);
                if (_1206 <= 0.0)
                {
                    _1178 = true;
                }
                else
                {
                    _1178 = any(abs(_1208.xy) > float2(1.0));
                }
                if (_1178)
                {
                    _1178 = true;
                }
                else
                {
                    _1178 = _1208.z < 0.0;
                }
                if (_1178)
                {
                    _1178 = true;
                }
                else
                {
                    _1178 = _1208.z > 1.0;
                }
                if (_1178)
                {
                    _1177 = 1.0;
                    break;
                }
                float2 _1317 = (_1208.xy * float2(0.5, -0.5)) + float2(0.5);
                if (draw.options.z > 0.0)
                {
                    _1312 = float2(_1317.x, 1.0 - _1317.y);
                }
                else
                {
                    _1312 = _1317;
                }
                uint2 _1336 = uint2(shadowImage.get_width(), shadowImage.get_height());
                float2 _1236 = float2(1.0) / float2(float(_1336.x), float(_1336.y));
                if (draw.shadow.w == 3.0)
                {
                    _1179 = 1;
                }
                else
                {
                    _1179 = 0;
                }
                int _1244 = -_1179;
                int _1180 = _1244;
                float _1181 = 0.0;
                for (;;)
                {
                    if (!(_1180 <= _1179))
                    {
                        break;
                    }
                    int _1182 = _1244;
                    for (;;)
                    {
                        if (!(_1182 <= _1179))
                        {
                            break;
                        }
                        if ((_1208.z - draw.shadow.x) > dot(shadowImage.sample(shadowImageSmplr, (_1312 + (float2(float(_1182), float(_1180)) * _1236)), level(0.0)).xyz, float3(1.0, 0.0039215688593685626983642578125, 1.5378700481960549950599670410156e-05)))
                        {
                            _1183 = 1.0;
                        }
                        else
                        {
                            _1183 = 0.0;
                        }
                        _1182++;
                        _1181 += _1183;
                        continue;
                    }
                    _1180++;
                    continue;
                }
                float _1300 = _1181;
                if (_1179 == 1)
                {
                    _1181 = 9.0;
                }
                else
                {
                    _1181 = 1.0;
                }
                _1177 = 1.0 - ((draw.shadow.y * _1300) / _1181);
                break;
            } while(false);
            lit = _370 * _1177;
        }
        else
        {
            lit = _370;
        }
        do
        {
            if (false)
            {
                _1360 = 0.100000001490116119384765625;
                break;
            }
            if (false)
            {
                _1361 = true;
            }
            else
            {
                _1361 = false;
            }
            if (_1361)
            {
                _1360 = 0.0350000001490116119384765625;
                break;
            }
            if (false)
            {
                _1361 = true;
            }
            else
            {
                _1361 = false;
            }
            if (_1361)
            {
                _1361 = true;
            }
            else
            {
                _1361 = false;
            }
            if (_1361)
            {
                _1360 = 0.0199999995529651641845703125;
                break;
            }
            _1360 = 0.0040000001899898052215576171875;
            break;
        } while(false);
        float _1358 = (0.62000000476837158203125 * smoothstep(0.07999999821186065673828125 - _1360, 0.07999999821186065673828125 + _1360, lit)) + (0.37999999523162841796875 * smoothstep(0.4199999868869781494140625 - _1360, 0.4199999868869781494140625 + _1360, lit));
        if (_372)
        {
            sunBand = _1358;
        }
        float _723 = dot(_251, fast::normalize(direction + _241));
        i++;
        light += (radiance * _1358);
        highlight += ((((radiance * ((albedo * 1.60000002384185791015625) + float3(0.070000000298023223876953125))) * smoothstep(0.5, 0.60000002384185791015625, powr(precise::max(1.0 - (_723 * _723), 0.0), 90.0))) * 0.800000011920928955078125) * step(0.5, _1358));
        continue;
    }
    float3 _1397;
    do
    {
        if (false)
        {
            _1397 = float3(1.15999996662139892578125, 0.86000001430511474609375, 0.86000001430511474609375);
            break;
        }
        if (false)
        {
            _1397 = float3(1.08000004291534423828125, 0.939999997615814208984375, 0.86000001430511474609375);
            break;
        }
        if (true)
        {
            _1397 = float3(1.03999996185302734375, 0.89999997615814208984375, 1.10000002384185791015625);
            break;
        }
        bool _1398;
        if (false)
        {
            _1398 = true;
        }
        else
        {
            _1398 = false;
        }
        if (_1398)
        {
            _1397 = float3(0.86000001430511474609375, 0.959999978542327880859375, 1.2200000286102294921875);
            break;
        }
        if (false)
        {
            _1397 = float3(0.939999997615814208984375, 0.87999999523162841796875, 1.2200000286102294921875);
            break;
        }
        _1397 = float3(0.89999997615814208984375, 0.920000016689300537109375, 1.2000000476837158203125);
        break;
    } while(false);
    float shade = 1.0 - sunBand;
    float2 _1427 = gl_FragCoord.xy * float2(0.20000000298023223876953125);
    float _1429 = _1427.x * 0.707099974155426025390625;
    float _1431 = _1427.y * 0.707099974155426025390625;
    float3 _1453 = in.input_worldPosition - draw.environment.data[2].xyz;
    float _1457 = length(_1453);
    float _1465 = (draw.environment.data[1].w * _1457) * exp(fast::clamp((-(in.input_worldPosition.y - draw.environment.data[3].x)) * draw.environment.data[2].w, -20.0, 20.0));
    float3 _1468 = _1453 / float3(precise::max(_1457, 9.9999999747524270787835121154785e-07));
    _1503 = false;
    float3 _1504;
    do
    {
        if (draw.environment.data[3].y <= 0.0)
        {
            _1503 = true;
            _1504 = draw.environment.data[1].xyz;
            break;
        }
        int _1505 = 0;
        float3 _1506;
        for (;;)
        {
            bool _1523_ladder_break = false;
            do
            {
                if (!(_1505 < int(draw.environment.data[0].w)))
                {
                    _1523_ladder_break = true;
                    break;
                }
                int _1534 = 2 * _1505;
                int _1535 = 4 + _1534;
                if (draw.environment.data[_1535].w != 0.0)
                {
                    break;
                }
                if (length(draw.environment.data[22].xyz) > 0.0)
                {
                    _1506 = draw.environment.data[22].xyz;
                }
                else
                {
                    _1506 = draw.environment.data[_1535].xyz;
                }
                float _1558 = draw.environment.data[3].z * draw.environment.data[3].z;
                _1503 = true;
                _1504 = draw.environment.data[1].xyz + ((draw.environment.data[5 + _1534].xyz * draw.environment.data[3].y) * ((1.0 - _1558) / powr(precise::max((1.0 + _1558) - ((2.0 * draw.environment.data[3].z) * dot(_1468, fast::normalize(_1506))), 9.9999997473787516355514526367188e-05), 1.5)));
                _1523_ladder_break = true;
                break;
            } while(false);
            if (_1523_ladder_break)
            {
                break;
            }
            _1505++;
            continue;
        }
        if (_1503)
        {
            break;
        }
        _1503 = true;
        _1504 = draw.environment.data[1].xyz;
        break;
    } while(false);
    float _1494 = (draw.environment.data[20].w * length(in.input_worldPosition - draw.environment.data[2].xyz)) * exp(fast::clamp((-(in.input_worldPosition.y - draw.environment.data[21].x)) * draw.environment.data[21].y, -20.0, 20.0));
    out.entryPointParam_hairFragment = float4(mix(mix(((((albedo * light) * mix(_1397, float3(1.0), float3(sunBand))) + (highlight * 0.550000011920928955078125)) + (((float3(1.0, 0.7799999713897705078125, 0.449999988079071044921875) * step(0.449999988079071044921875, powr(1.0 - abs(dot(n, _241)), 3.0))) * 0.180000007152557373046875) * sunBand)) * (1.0 - ((0.2800000011920928955078125 * step(length(fract(float2(_1429 - _1431, _1429 + _1431)) - float2(0.5)), shade * 0.341000020503997802734375)) * shade)), _1504, float3(1.0 - exp((-_1465) * _1465))), draw.environment.data[20].xyz, float3(1.0 - exp((-_1494) * _1494))), 1.0);
    return out;
}

