#include <metal_stdlib>
#include <simd/simd.h>

using namespace metal;

struct PersonParameters_std140
{
    float bumpScale;
    float atlasWidth;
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

struct personFragment_out
{
    float4 entryPointParam_personFragment [[color(0)]];
};

struct personFragment_in
{
    float3 input_worldPosition [[user(locn0)]];
    float3 input_worldNormal [[user(locn1)]];
    float2 input_texcoord [[user(locn2)]];
    float4 input_vertexColor [[user(locn3)]];
};

fragment personFragment_out personFragment(personFragment_in in [[stage_in]], constant Draw3D_std140& draw [[buffer(2)]], constant PersonParameters_std140& parameters [[buffer(9)]], texture2d<float> base [[texture(0)]], texture2d<float> shadowImage [[texture(1)]], sampler baseSmplr [[sampler(0)]], sampler shadowImageSmplr [[sampler(1)]], bool gl_FrontFacing [[front_facing]], float4 gl_FragCoord [[position]])
{
    bool _1863 = false;
    personFragment_out out = {};
    int finish = int(in.input_vertexColor.w * 64.0) / 5;
    bool skin = finish == 4;
    bool _96 = finish == 9;
    float4 _sampled = base.sample(baseSmplr, in.input_texcoord);
    float3 _1258 = dfdx(in.input_worldPosition);
    float3 _1265 = dfdy(in.input_worldPosition);
    float2 _1268 = dfdx(in.input_texcoord);
    float2 _1275 = dfdy(in.input_texcoord);
    float2 _1272 = -_1275;
    float near = 1.0 - smoothstep(1.0, 2.5, sqrt(precise::max(dot(_1268, _1268), dot(_1272, _1272))) * parameters.atlasWidth);
    float _161 = _sampled.x - 0.5;
    float height = ((_161 * 0.006000000052154064178466796875) * parameters.bumpScale) * near;
    float _1278 = dfdx(height);
    float _1285 = dfdy(height);
    float3 _191 = fast::normalize(in.input_worldNormal);
    float3 n;
    if (!gl_FrontFacing)
    {
        n = -_191;
    }
    else
    {
        n = _191;
    }
    float3 _202 = n;
    float3 _203 = cross(-_1265, _202);
    float _206 = dot(_1258, _203);
    float sunBand;
    if (_206 < 0.0)
    {
        sunBand = -1.0;
    }
    else
    {
        sunBand = 1.0;
    }
    float _218 = sunBand;
    float3 _221 = n;
    float3 _224 = fast::normalize((_221 * abs(_206)) - (((_203 * _1278) + (cross(_202, _1258) * (-_1285))) * _218));
    float _230 = mix(1.0, _sampled.y, 0.3499999940395355224609375 + (0.64999997615814208984375 * near));
    float3 albedo;
    if (skin)
    {
        float red = _sampled.z;
        albedo = in.input_vertexColor.xyz * mix(float3(1.0), mix(float3(1.0, 0.800000011920928955078125, 0.7799999713897705078125), float3(0.920000016689300537109375, 0.62000000476837158203125, 0.60000002384185791015625), float3(smoothstep(0.3499999940395355224609375, 0.949999988079071044921875, red))), float3(fast::clamp(red * 1.60000002384185791015625, 0.0, 1.0)));
    }
    else
    {
        albedo = in.input_vertexColor.xyz;
    }
    float3 _263 = mix(albedo * (0.819999992847442626953125 + (0.180000007152557373046875 * _230)), float3(0.0199999995529651641845703125, 0.01200000010430812835693359375, 0.00999999977648258209228515625), float3(_sampled.w));
    float3 _311 = fast::normalize(draw.environment.data[2].xyz - in.input_worldPosition);
    float3 strand = float3(0.0, 1.0, 0.0) - (_224 * _224.y);
    float3 _329 = fast::normalize((strand + (cross(_224, float3(1.0, 0.0, 0.0)) * (1.0 - precise::min(dot(strand, strand) * 25.0, 1.0)))) + ((_224 * _161) * 1.2000000476837158203125));
    if (skin)
    {
        n = float3(1.08000004291534423828125, 0.9700000286102294921875, 0.89999997615814208984375);
    }
    else
    {
        n = float3(1.0);
    }
    sunBand = 0.0;
    int i = 0;
    float3 light = (draw.environment.data[0].xyz * _230) * n;
    float3 highlight = float3(0.0);
    float lit;
    float3 highlight_1;
    float shine;
    float _22;
    float3 _1308;
    float _1309;
    float _1366;
    bool _1367;
    int _1368;
    float _1372;
    float2 _1501;
    float _1537;
    bool _1538;
    int _1539;
    float _1543;
    float2 _1672;
    float _1720;
    bool _1721;
    for (;;)
    {
        if (!(i < int(draw.environment.data[0].w)))
        {
            break;
        }
        int _1312 = 2 * i;
        int _1313 = 4 + _1312;
        bool _1318 = draw.environment.data[_1313].w > 0.0;
        if (_1318)
        {
            _1308 = draw.environment.data[_1313].xyz - in.input_worldPosition;
        }
        else
        {
            _1308 = draw.environment.data[_1313].xyz;
        }
        float _1327 = precise::max(length(_1308), 9.9999999747524270787835121154785e-07);
        float3 direction = _1308 / float3(_1327);
        if (_1318)
        {
            _1309 = precise::max(1.0 - (_1327 / draw.environment.data[_1313].w), 0.0);
        }
        else
        {
            _1309 = 1.0;
        }
        if (dot(draw.spotCones.data[i].xyz, draw.spotCones.data[i].xyz) > 0.0)
        {
            _1309 *= smoothstep(draw.spotCones.data[i].w, draw.environment.data[5 + _1312].w, dot(-direction, draw.spotCones.data[i].xyz));
        }
        float3 radiance = (draw.environment.data[5 + _1312].xyz * _1309) * _1309;
        float _458 = precise::max(dot(_224, direction), 0.0);
        bool _460 = i == 0;
        if (_460)
        {
            if (skin)
            {
                do
                {
                    if (draw.shadow.w == 1.0)
                    {
                        _1538 = true;
                    }
                    else
                    {
                        _1538 = draw.shadow.w == 3.0;
                    }
                    if (!_1538)
                    {
                        _1537 = 1.0;
                        break;
                    }
                    float4 _1564 = draw.shadowView * float4(in.input_worldPosition, 1.0);
                    float _1566 = _1564.w;
                    float3 _1568 = _1564.xyz / float3(_1566);
                    if (_1566 <= 0.0)
                    {
                        _1538 = true;
                    }
                    else
                    {
                        _1538 = any(abs(_1568.xy) > float2(1.0));
                    }
                    if (_1538)
                    {
                        _1538 = true;
                    }
                    else
                    {
                        _1538 = _1568.z < 0.0;
                    }
                    if (_1538)
                    {
                        _1538 = true;
                    }
                    else
                    {
                        _1538 = _1568.z > 1.0;
                    }
                    if (_1538)
                    {
                        _1537 = 1.0;
                        break;
                    }
                    float2 _1677 = (_1568.xy * float2(0.5, -0.5)) + float2(0.5);
                    if (draw.options.z > 0.0)
                    {
                        _1672 = float2(_1677.x, 1.0 - _1677.y);
                    }
                    else
                    {
                        _1672 = _1677;
                    }
                    uint2 _1696 = uint2(shadowImage.get_width(), shadowImage.get_height());
                    float2 _1596 = float2(1.0) / float2(float(_1696.x), float(_1696.y));
                    if (draw.shadow.w == 3.0)
                    {
                        _1539 = 1;
                    }
                    else
                    {
                        _1539 = 0;
                    }
                    int _1604 = -_1539;
                    int _1540 = _1604;
                    float _1541 = 0.0;
                    for (;;)
                    {
                        if (!(_1540 <= _1539))
                        {
                            break;
                        }
                        int _1542 = _1604;
                        for (;;)
                        {
                            if (!(_1542 <= _1539))
                            {
                                break;
                            }
                            if ((_1568.z - draw.shadow.x) > dot(shadowImage.sample(shadowImageSmplr, (_1672 + (float2(float(_1542), float(_1540)) * _1596)), level(0.0)).xyz, float3(1.0, 0.0039215688593685626983642578125, 1.5378700481960549950599670410156e-05)))
                            {
                                _1543 = 1.0;
                            }
                            else
                            {
                                _1543 = 0.0;
                            }
                            _1542++;
                            _1541 += _1543;
                            continue;
                        }
                        _1540++;
                        continue;
                    }
                    float _1660 = _1541;
                    if (_1539 == 1)
                    {
                        _1541 = 9.0;
                    }
                    else
                    {
                        _1541 = 1.0;
                    }
                    _1537 = 1.0 - ((draw.shadow.y * _1660) / _1541);
                    break;
                } while(false);
                lit = mix(1.0, _1537, 0.300000011920928955078125);
            }
            else
            {
                do
                {
                    if (draw.shadow.w == 1.0)
                    {
                        _1367 = true;
                    }
                    else
                    {
                        _1367 = draw.shadow.w == 3.0;
                    }
                    if (!_1367)
                    {
                        _1366 = 1.0;
                        break;
                    }
                    float4 _1393 = draw.shadowView * float4(in.input_worldPosition, 1.0);
                    float _1395 = _1393.w;
                    float3 _1397 = _1393.xyz / float3(_1395);
                    if (_1395 <= 0.0)
                    {
                        _1367 = true;
                    }
                    else
                    {
                        _1367 = any(abs(_1397.xy) > float2(1.0));
                    }
                    if (_1367)
                    {
                        _1367 = true;
                    }
                    else
                    {
                        _1367 = _1397.z < 0.0;
                    }
                    if (_1367)
                    {
                        _1367 = true;
                    }
                    else
                    {
                        _1367 = _1397.z > 1.0;
                    }
                    if (_1367)
                    {
                        _1366 = 1.0;
                        break;
                    }
                    float2 _1506 = (_1397.xy * float2(0.5, -0.5)) + float2(0.5);
                    if (draw.options.z > 0.0)
                    {
                        _1501 = float2(_1506.x, 1.0 - _1506.y);
                    }
                    else
                    {
                        _1501 = _1506;
                    }
                    uint2 _1525 = uint2(shadowImage.get_width(), shadowImage.get_height());
                    float2 _1425 = float2(1.0) / float2(float(_1525.x), float(_1525.y));
                    if (draw.shadow.w == 3.0)
                    {
                        _1368 = 1;
                    }
                    else
                    {
                        _1368 = 0;
                    }
                    int _1433 = -_1368;
                    int _1369 = _1433;
                    float _1370 = 0.0;
                    for (;;)
                    {
                        if (!(_1369 <= _1368))
                        {
                            break;
                        }
                        int _1371 = _1433;
                        for (;;)
                        {
                            if (!(_1371 <= _1368))
                            {
                                break;
                            }
                            if ((_1397.z - draw.shadow.x) > dot(shadowImage.sample(shadowImageSmplr, (_1501 + (float2(float(_1371), float(_1369)) * _1425)), level(0.0)).xyz, float3(1.0, 0.0039215688593685626983642578125, 1.5378700481960549950599670410156e-05)))
                            {
                                _1372 = 1.0;
                            }
                            else
                            {
                                _1372 = 0.0;
                            }
                            _1371++;
                            _1370 += _1372;
                            continue;
                        }
                        _1369++;
                        continue;
                    }
                    float _1489 = _1370;
                    if (_1368 == 1)
                    {
                        _1370 = 9.0;
                    }
                    else
                    {
                        _1370 = 1.0;
                    }
                    _1366 = 1.0 - ((draw.shadow.y * _1489) / _1370);
                    break;
                } while(false);
                lit = _1366;
            }
            lit = _458 * lit;
        }
        else
        {
            lit = _458;
        }
        do
        {
            if (finish == 4)
            {
                _1720 = 0.100000001490116119384765625;
                break;
            }
            if (finish == 6)
            {
                _1721 = true;
            }
            else
            {
                _1721 = finish == 3;
            }
            if (_1721)
            {
                _1720 = 0.0350000001490116119384765625;
                break;
            }
            if (finish == 5)
            {
                _1721 = true;
            }
            else
            {
                _1721 = finish == 0;
            }
            if (_1721)
            {
                _1721 = true;
            }
            else
            {
                _1721 = finish == 8;
            }
            if (_1721)
            {
                _1720 = 0.0199999995529651641845703125;
                break;
            }
            _1720 = 0.0040000001899898052215576171875;
            break;
        } while(false);
        float _1718 = (0.62000000476837158203125 * smoothstep(0.07999999821186065673828125 - _1720, 0.07999999821186065673828125 + _1720, lit)) + (0.37999999523162841796875 * smoothstep(0.4199999868869781494140625 - _1720, 0.4199999868869781494140625 + _1720, lit));
        if (_460)
        {
            sunBand = _1718;
        }
        float3 _817 = light;
        float3 light_1 = _817 + (radiance * (_1718 * (0.85000002384185791015625 + (0.1500000059604644775390625 * _230))));
        float3 _821 = fast::normalize(direction + _311);
        float _823 = precise::max(dot(_224, _821), 0.0);
        if (skin)
        {
            light = light_1 + (((radiance * float3(0.550000011920928955078125, 0.1599999964237213134765625, 0.07999999821186065673828125)) * (smoothstep(0.0, 0.100000001490116119384765625, lit) * (1.0 - smoothstep(0.100000001490116119384765625, 0.3400000035762786865234375, lit)))) * 0.550000011920928955078125);
            highlight += ((radiance * ((powr(_823, 12.0) * 0.070000000298023223876953125) + ((step(0.60000002384185791015625, powr(_823, 48.0)) * smoothstep(0.699999988079071044921875, 0.949999988079071044921875, _sampled.z)) * 0.5))) * step(0.5, _1718));
        }
        else
        {
            if (_96)
            {
                float _863 = dot(_329, _821);
                highlight_1 = highlight + ((((radiance * ((_263 * 1.60000002384185791015625) + float3(0.070000000298023223876953125))) * smoothstep(0.5, 0.60000002384185791015625, powr(precise::max(1.0 - (_863 * _863), 0.0), 90.0))) * 0.800000011920928955078125) * step(0.5, _1718));
            }
            else
            {
                if (finish == 8)
                {
                    shine = 0.3499999940395355224609375;
                }
                else
                {
                    if (finish == 2)
                    {
                        shine = 1.0;
                    }
                    else
                    {
                        if (finish == 1)
                        {
                            shine = 0.800000011920928955078125;
                        }
                        else
                        {
                            shine = 0.0;
                        }
                    }
                }
                if (_460)
                {
                    _22 = step(0.5, _1718);
                }
                else
                {
                    _22 = 1.0;
                }
                highlight_1 = highlight + (((radiance * step(0.550000011920928955078125, powr(_823, 60.0))) * shine) * _22);
            }
            light = light_1;
            highlight = highlight_1;
        }
        i++;
        continue;
    }
    float3 _1757;
    do
    {
        if (finish == 4)
        {
            _1757 = float3(1.15999996662139892578125, 0.86000001430511474609375, 0.86000001430511474609375);
            break;
        }
        if (finish == 5)
        {
            _1757 = float3(1.08000004291534423828125, 0.939999997615814208984375, 0.86000001430511474609375);
            break;
        }
        if (finish == 9)
        {
            _1757 = float3(1.03999996185302734375, 0.89999997615814208984375, 1.10000002384185791015625);
            break;
        }
        bool _1758;
        if (finish == 1)
        {
            _1758 = true;
        }
        else
        {
            _1758 = finish == 2;
        }
        if (_1758)
        {
            _1757 = float3(0.86000001430511474609375, 0.959999978542327880859375, 1.2200000286102294921875);
            break;
        }
        if (finish == 3)
        {
            _1757 = float3(0.939999997615814208984375, 0.87999999523162841796875, 1.2200000286102294921875);
            break;
        }
        _1757 = float3(0.89999997615814208984375, 0.920000016689300537109375, 1.2000000476837158203125);
        break;
    } while(false);
    if (skin)
    {
        lit = 1.39999997615814208984375;
    }
    else
    {
        lit = 1.0;
    }
    float shade = 1.0 - sunBand;
    float2 _1787 = gl_FragCoord.xy * float2(0.20000000298023223876953125);
    float _1789 = _1787.x * 0.707099974155426025390625;
    float _1791 = _1787.y * 0.707099974155426025390625;
    float3 _1813 = in.input_worldPosition - draw.environment.data[2].xyz;
    float _1817 = length(_1813);
    float _1825 = (draw.environment.data[1].w * _1817) * exp(fast::clamp((-(in.input_worldPosition.y - draw.environment.data[3].x)) * draw.environment.data[2].w, -20.0, 20.0));
    float3 _1828 = _1813 / float3(precise::max(_1817, 9.9999999747524270787835121154785e-07));
    _1863 = false;
    float3 _1864;
    do
    {
        if (draw.environment.data[3].y <= 0.0)
        {
            _1863 = true;
            _1864 = draw.environment.data[1].xyz;
            break;
        }
        int _1865 = 0;
        float3 _1866;
        for (;;)
        {
            bool _1883_ladder_break = false;
            do
            {
                if (!(_1865 < int(draw.environment.data[0].w)))
                {
                    _1883_ladder_break = true;
                    break;
                }
                int _1894 = 2 * _1865;
                int _1895 = 4 + _1894;
                if (draw.environment.data[_1895].w != 0.0)
                {
                    break;
                }
                if (length(draw.environment.data[22].xyz) > 0.0)
                {
                    _1866 = draw.environment.data[22].xyz;
                }
                else
                {
                    _1866 = draw.environment.data[_1895].xyz;
                }
                float _1918 = draw.environment.data[3].z * draw.environment.data[3].z;
                _1863 = true;
                _1864 = draw.environment.data[1].xyz + ((draw.environment.data[5 + _1894].xyz * draw.environment.data[3].y) * ((1.0 - _1918) / powr(precise::max((1.0 + _1918) - ((2.0 * draw.environment.data[3].z) * dot(_1828, fast::normalize(_1866))), 9.9999997473787516355514526367188e-05), 1.5)));
                _1883_ladder_break = true;
                break;
            } while(false);
            if (_1883_ladder_break)
            {
                break;
            }
            _1865++;
            continue;
        }
        if (_1863)
        {
            break;
        }
        _1863 = true;
        _1864 = draw.environment.data[1].xyz;
        break;
    } while(false);
    float _1854 = (draw.environment.data[20].w * length(in.input_worldPosition - draw.environment.data[2].xyz)) * exp(fast::clamp((-(in.input_worldPosition.y - draw.environment.data[21].x)) * draw.environment.data[21].y, -20.0, 20.0));
    out.entryPointParam_personFragment = float4(mix(mix(((((_263 * light) * mix(_1757, float3(1.0), float3(sunBand))) + (highlight * 0.550000011920928955078125)) + ((((float3(1.0, 0.7799999713897705078125, 0.449999988079071044921875) * step(0.449999988079071044921875, powr(1.0 - precise::max(dot(_224, _311), 0.0), 3.0))) * 0.180000007152557373046875) * lit) * sunBand)) * (1.0 - ((0.2800000011920928955078125 * step(length(fract(float2(_1789 - _1791, _1789 + _1791)) - float2(0.5)), shade * 0.341000020503997802734375)) * shade)), _1864, float3(1.0 - exp((-_1825) * _1825))), draw.environment.data[20].xyz, float3(1.0 - exp((-_1854) * _1854))), 1.0);
    return out;
}

