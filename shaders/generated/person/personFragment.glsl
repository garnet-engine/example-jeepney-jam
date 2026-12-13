#version 330

struct _Array_std140_matrix_float_4_4_32
{
    mat4 data[32];
};

struct _Array_std140_vector_float_4_23
{
    vec4 data[23];
};

struct _Array_std140_matrix_float_4_4_128
{
    mat4 data[128];
};

struct _Array_std140_vector_float_4_6
{
    vec4 data[6];
};

struct _Array_std140_vector_float_4_8
{
    vec4 data[8];
};

struct _Array_std140_vector_float_4_48
{
    vec4 data[48];
};

struct _Array_std140_vector_float_4_15
{
    vec4 data[15];
};

struct _Array_std140_vector_float_4_2
{
    vec4 data[2];
};

layout(std140) uniform garnet_block9
{
    float bumpScale;
    float atlasWidth;
} parameters;

layout(std140) uniform garnet_block2
{
    layout(row_major) mat4 viewProjection;
    layout(row_major) _Array_std140_matrix_float_4_4_32 models;
    vec4 tint;
    vec4 material;
    vec4 attributes;
    vec4 uvU;
    vec4 uvV;
    _Array_std140_vector_float_4_23 environment;
    vec4 options;
    layout(row_major) mat4 shadowView;
    vec4 shadow;
    layout(row_major) _Array_std140_matrix_float_4_4_128 joints;
    vec4 physical;
    vec4 emission;
    vec4 mapFlags;
    _Array_std140_vector_float_4_6 diffuseProbe;
    _Array_std140_vector_float_4_8 spotCones;
    _Array_std140_vector_float_4_48 boundShadow;
    vec4 outline;
    vec4 clipPlane;
    layout(row_major) mat4 inverseViewProjection;
    vec4 sceneDepthParams;
    _Array_std140_vector_float_4_15 cascadeShadow;
    _Array_std140_vector_float_4_2 sceneEnv;
    vec4 lightmap;
    vec4 lightmapRect;
    layout(row_major) mat4 previousViewProjection;
    layout(row_major) mat4 previousModel;
    vec4 probeBoundsMin;
    vec4 probeBoundsMax;
    vec4 probeGrid;
    vec4 clusterParams;
    vec4 reflectionBoundsMin;
    vec4 reflectionBoundsMax;
    vec4 reflectionOrigin;
    _Array_std140_vector_float_4_2 morphWeights;
    vec4 morphParams;
    vec4 clusterGridParams;
    vec4 clusterDepthParams;
    vec4 clusterViewZ;
    vec4 instanceParams;
} draw;

uniform sampler2D garnet_sampler0;
uniform sampler2D garnet_sampler1;

in vec3 garnet_varying0;
in vec2 garnet_varying2;
in vec4 garnet_varying3;
in vec3 garnet_varying1;
layout(location = 0) out vec4 entryPointParam_personFragment;

mat4 spvWorkaroundRowMajor(mat4 wrap) { return wrap; }

void main()
{
    bool _1857 = false;
    int finish = int(garnet_varying3.w * 64.0) / 5;
    bool skin = finish == 4;
    bool _96 = finish == 9;
    vec4 _sampled = texture(garnet_sampler0, garnet_varying2);
    vec3 _1255 = dFdx(garnet_varying0);
    vec3 _1261 = dFdy(garnet_varying0);
    vec2 _1264 = dFdx(garnet_varying2);
    vec2 _1270 = dFdy(garnet_varying2);
    float near = 1.0 - smoothstep(1.0, 2.5, sqrt(max(dot(_1264, _1264), dot(_1270, _1270))) * parameters.atlasWidth);
    float _159 = _sampled.x - 0.5;
    float height = ((_159 * 0.006000000052154064178466796875) * parameters.bumpScale) * near;
    float _1273 = dFdx(height);
    float _1279 = dFdy(height);
    vec3 _188 = normalize(garnet_varying1);
    vec3 n;
    if (!gl_FrontFacing)
    {
        n = -_188;
    }
    else
    {
        n = _188;
    }
    vec3 _199 = n;
    vec3 _200 = cross(_1261, _199);
    float _203 = dot(_1255, _200);
    float sunBand;
    if (_203 < 0.0)
    {
        sunBand = -1.0;
    }
    else
    {
        sunBand = 1.0;
    }
    float _215 = sunBand;
    vec3 _218 = n;
    vec3 _221 = normalize((_218 * abs(_203)) - (((_200 * _1273) + (cross(_199, _1255) * _1279)) * _215));
    float _227 = mix(1.0, _sampled.y, 0.3499999940395355224609375 + (0.64999997615814208984375 * near));
    vec3 albedo;
    if (skin)
    {
        float red = _sampled.z;
        albedo = garnet_varying3.xyz * mix(vec3(1.0), mix(vec3(1.0, 0.800000011920928955078125, 0.7799999713897705078125), vec3(0.920000016689300537109375, 0.62000000476837158203125, 0.60000002384185791015625), vec3(smoothstep(0.3499999940395355224609375, 0.949999988079071044921875, red))), vec3(clamp(red * 1.60000002384185791015625, 0.0, 1.0)));
    }
    else
    {
        albedo = garnet_varying3.xyz;
    }
    vec3 _260 = mix(albedo * (0.819999992847442626953125 + (0.180000007152557373046875 * _227)), vec3(0.0199999995529651641845703125, 0.01200000010430812835693359375, 0.00999999977648258209228515625), vec3(_sampled.w));
    vec3 _308 = normalize(draw.environment.data[2].xyz - garnet_varying0);
    vec3 strand = vec3(0.0, 1.0, 0.0) - (_221 * _221.y);
    vec3 _326 = normalize((strand + (cross(_221, vec3(1.0, 0.0, 0.0)) * (1.0 - min(dot(strand, strand) * 25.0, 1.0)))) + ((_221 * _159) * 1.2000000476837158203125));
    if (skin)
    {
        n = vec3(1.08000004291534423828125, 0.9700000286102294921875, 0.89999997615814208984375);
    }
    else
    {
        n = vec3(1.0);
    }
    sunBand = 0.0;
    int i = 0;
    vec3 light = (draw.environment.data[0].xyz * _227) * n;
    vec3 highlight = vec3(0.0);
    float lit;
    vec3 highlight_1;
    float shine;
    float _22;
    vec3 _1302;
    float _1303;
    float _1360;
    bool _1361;
    int _1362;
    float _1366;
    vec2 _1495;
    float _1531;
    bool _1532;
    int _1533;
    float _1537;
    vec2 _1666;
    float _1714;
    bool _1715;
    for (;;)
    {
        if (!(i < int(draw.environment.data[0].w)))
        {
            break;
        }
        int _1306 = 2 * i;
        int _1307 = 4 + _1306;
        bool _1312 = draw.environment.data[_1307].w > 0.0;
        if (_1312)
        {
            _1302 = draw.environment.data[_1307].xyz - garnet_varying0;
        }
        else
        {
            _1302 = draw.environment.data[_1307].xyz;
        }
        float _1321 = max(length(_1302), 9.9999999747524270787835121154785e-07);
        vec3 direction = _1302 / vec3(_1321);
        if (_1312)
        {
            _1303 = max(1.0 - (_1321 / draw.environment.data[_1307].w), 0.0);
        }
        else
        {
            _1303 = 1.0;
        }
        if (dot(draw.spotCones.data[i].xyz, draw.spotCones.data[i].xyz) > 0.0)
        {
            _1303 *= smoothstep(draw.spotCones.data[i].w, draw.environment.data[5 + _1306].w, dot(-direction, draw.spotCones.data[i].xyz));
        }
        vec3 radiance = (draw.environment.data[5 + _1306].xyz * _1303) * _1303;
        float _455 = max(dot(_221, direction), 0.0);
        bool _457 = i == 0;
        if (_457)
        {
            if (skin)
            {
                do
                {
                    if (draw.shadow.w == 1.0)
                    {
                        _1532 = true;
                    }
                    else
                    {
                        _1532 = draw.shadow.w == 3.0;
                    }
                    if (!_1532)
                    {
                        _1531 = 1.0;
                        break;
                    }
                    vec4 _1558 = vec4(garnet_varying0, 1.0) * spvWorkaroundRowMajor(draw.shadowView);
                    float _1560 = _1558.w;
                    vec3 _1562 = _1558.xyz / vec3(_1560);
                    if (_1560 <= 0.0)
                    {
                        _1532 = true;
                    }
                    else
                    {
                        _1532 = any(greaterThan(abs(_1562.xy), vec2(1.0)));
                    }
                    if (_1532)
                    {
                        _1532 = true;
                    }
                    else
                    {
                        _1532 = _1562.z < 0.0;
                    }
                    if (_1532)
                    {
                        _1532 = true;
                    }
                    else
                    {
                        _1532 = _1562.z > 1.0;
                    }
                    if (_1532)
                    {
                        _1531 = 1.0;
                        break;
                    }
                    vec2 _1671 = (_1562.xy * vec2(0.5, -0.5)) + vec2(0.5);
                    if (draw.options.z > 0.0)
                    {
                        _1666 = vec2(_1671.x, 1.0 - _1671.y);
                    }
                    else
                    {
                        _1666 = _1671;
                    }
                    uvec2 _1690 = uvec2(textureSize(garnet_sampler1, 0));
                    vec2 _1590 = vec2(1.0) / vec2(float(_1690.x), float(_1690.y));
                    if (draw.shadow.w == 3.0)
                    {
                        _1533 = 1;
                    }
                    else
                    {
                        _1533 = 0;
                    }
                    int _1598 = -_1533;
                    int _1534 = _1598;
                    float _1535 = 0.0;
                    for (;;)
                    {
                        if (!(_1534 <= _1533))
                        {
                            break;
                        }
                        int _1536 = _1598;
                        for (;;)
                        {
                            if (!(_1536 <= _1533))
                            {
                                break;
                            }
                            if ((_1562.z - draw.shadow.x) > dot(textureLod(garnet_sampler1, _1666 + (vec2(float(_1536), float(_1534)) * _1590), 0.0).xyz, vec3(1.0, 0.0039215688593685626983642578125, 1.5378700481960549950599670410156e-05)))
                            {
                                _1537 = 1.0;
                            }
                            else
                            {
                                _1537 = 0.0;
                            }
                            _1536++;
                            _1535 += _1537;
                            continue;
                        }
                        _1534++;
                        continue;
                    }
                    float _1654 = _1535;
                    if (_1533 == 1)
                    {
                        _1535 = 9.0;
                    }
                    else
                    {
                        _1535 = 1.0;
                    }
                    _1531 = 1.0 - ((draw.shadow.y * _1654) / _1535);
                    break;
                } while(false);
                lit = mix(1.0, _1531, 0.300000011920928955078125);
            }
            else
            {
                do
                {
                    if (draw.shadow.w == 1.0)
                    {
                        _1361 = true;
                    }
                    else
                    {
                        _1361 = draw.shadow.w == 3.0;
                    }
                    if (!_1361)
                    {
                        _1360 = 1.0;
                        break;
                    }
                    vec4 _1387 = vec4(garnet_varying0, 1.0) * spvWorkaroundRowMajor(draw.shadowView);
                    float _1389 = _1387.w;
                    vec3 _1391 = _1387.xyz / vec3(_1389);
                    if (_1389 <= 0.0)
                    {
                        _1361 = true;
                    }
                    else
                    {
                        _1361 = any(greaterThan(abs(_1391.xy), vec2(1.0)));
                    }
                    if (_1361)
                    {
                        _1361 = true;
                    }
                    else
                    {
                        _1361 = _1391.z < 0.0;
                    }
                    if (_1361)
                    {
                        _1361 = true;
                    }
                    else
                    {
                        _1361 = _1391.z > 1.0;
                    }
                    if (_1361)
                    {
                        _1360 = 1.0;
                        break;
                    }
                    vec2 _1500 = (_1391.xy * vec2(0.5, -0.5)) + vec2(0.5);
                    if (draw.options.z > 0.0)
                    {
                        _1495 = vec2(_1500.x, 1.0 - _1500.y);
                    }
                    else
                    {
                        _1495 = _1500;
                    }
                    uvec2 _1519 = uvec2(textureSize(garnet_sampler1, 0));
                    vec2 _1419 = vec2(1.0) / vec2(float(_1519.x), float(_1519.y));
                    if (draw.shadow.w == 3.0)
                    {
                        _1362 = 1;
                    }
                    else
                    {
                        _1362 = 0;
                    }
                    int _1427 = -_1362;
                    int _1363 = _1427;
                    float _1364 = 0.0;
                    for (;;)
                    {
                        if (!(_1363 <= _1362))
                        {
                            break;
                        }
                        int _1365 = _1427;
                        for (;;)
                        {
                            if (!(_1365 <= _1362))
                            {
                                break;
                            }
                            if ((_1391.z - draw.shadow.x) > dot(textureLod(garnet_sampler1, _1495 + (vec2(float(_1365), float(_1363)) * _1419), 0.0).xyz, vec3(1.0, 0.0039215688593685626983642578125, 1.5378700481960549950599670410156e-05)))
                            {
                                _1366 = 1.0;
                            }
                            else
                            {
                                _1366 = 0.0;
                            }
                            _1365++;
                            _1364 += _1366;
                            continue;
                        }
                        _1363++;
                        continue;
                    }
                    float _1483 = _1364;
                    if (_1362 == 1)
                    {
                        _1364 = 9.0;
                    }
                    else
                    {
                        _1364 = 1.0;
                    }
                    _1360 = 1.0 - ((draw.shadow.y * _1483) / _1364);
                    break;
                } while(false);
                lit = _1360;
            }
            lit = _455 * lit;
        }
        else
        {
            lit = _455;
        }
        do
        {
            if (finish == 4)
            {
                _1714 = 0.100000001490116119384765625;
                break;
            }
            if (finish == 6)
            {
                _1715 = true;
            }
            else
            {
                _1715 = finish == 3;
            }
            if (_1715)
            {
                _1714 = 0.0350000001490116119384765625;
                break;
            }
            if (finish == 5)
            {
                _1715 = true;
            }
            else
            {
                _1715 = finish == 0;
            }
            if (_1715)
            {
                _1715 = true;
            }
            else
            {
                _1715 = finish == 8;
            }
            if (_1715)
            {
                _1714 = 0.0199999995529651641845703125;
                break;
            }
            _1714 = 0.0040000001899898052215576171875;
            break;
        } while(false);
        float _1712 = (0.62000000476837158203125 * smoothstep(0.07999999821186065673828125 - _1714, 0.07999999821186065673828125 + _1714, lit)) + (0.37999999523162841796875 * smoothstep(0.4199999868869781494140625 - _1714, 0.4199999868869781494140625 + _1714, lit));
        if (_457)
        {
            sunBand = _1712;
        }
        vec3 _814 = light;
        vec3 light_1 = _814 + (radiance * (_1712 * (0.85000002384185791015625 + (0.1500000059604644775390625 * _227))));
        vec3 _818 = normalize(direction + _308);
        float _820 = max(dot(_221, _818), 0.0);
        if (skin)
        {
            light = light_1 + (((radiance * vec3(0.550000011920928955078125, 0.1599999964237213134765625, 0.07999999821186065673828125)) * (smoothstep(0.0, 0.100000001490116119384765625, lit) * (1.0 - smoothstep(0.100000001490116119384765625, 0.3400000035762786865234375, lit)))) * 0.550000011920928955078125);
            highlight += ((radiance * ((pow(_820, 12.0) * 0.070000000298023223876953125) + ((step(0.60000002384185791015625, pow(_820, 48.0)) * smoothstep(0.699999988079071044921875, 0.949999988079071044921875, _sampled.z)) * 0.5))) * step(0.5, _1712));
        }
        else
        {
            if (_96)
            {
                float _860 = dot(_326, _818);
                highlight_1 = highlight + ((((radiance * ((_260 * 1.60000002384185791015625) + vec3(0.070000000298023223876953125))) * smoothstep(0.5, 0.60000002384185791015625, pow(max(1.0 - (_860 * _860), 0.0), 90.0))) * 0.800000011920928955078125) * step(0.5, _1712));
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
                if (_457)
                {
                    _22 = step(0.5, _1712);
                }
                else
                {
                    _22 = 1.0;
                }
                highlight_1 = highlight + (((radiance * step(0.550000011920928955078125, pow(_820, 60.0))) * shine) * _22);
            }
            light = light_1;
            highlight = highlight_1;
        }
        i++;
        continue;
    }
    vec3 _1751;
    do
    {
        if (finish == 4)
        {
            _1751 = vec3(1.15999996662139892578125, 0.86000001430511474609375, 0.86000001430511474609375);
            break;
        }
        if (finish == 5)
        {
            _1751 = vec3(1.08000004291534423828125, 0.939999997615814208984375, 0.86000001430511474609375);
            break;
        }
        if (finish == 9)
        {
            _1751 = vec3(1.03999996185302734375, 0.89999997615814208984375, 1.10000002384185791015625);
            break;
        }
        bool _1752;
        if (finish == 1)
        {
            _1752 = true;
        }
        else
        {
            _1752 = finish == 2;
        }
        if (_1752)
        {
            _1751 = vec3(0.86000001430511474609375, 0.959999978542327880859375, 1.2200000286102294921875);
            break;
        }
        if (finish == 3)
        {
            _1751 = vec3(0.939999997615814208984375, 0.87999999523162841796875, 1.2200000286102294921875);
            break;
        }
        _1751 = vec3(0.89999997615814208984375, 0.920000016689300537109375, 1.2000000476837158203125);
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
    vec2 _1781 = gl_FragCoord.xy * vec2(0.20000000298023223876953125);
    float _1783 = _1781.x * 0.707099974155426025390625;
    float _1785 = _1781.y * 0.707099974155426025390625;
    vec3 _1807 = garnet_varying0 - draw.environment.data[2].xyz;
    float _1811 = length(_1807);
    float _1819 = (draw.environment.data[1].w * _1811) * exp(clamp((-(garnet_varying0.y - draw.environment.data[3].x)) * draw.environment.data[2].w, -20.0, 20.0));
    vec3 _1822 = _1807 / vec3(max(_1811, 9.9999999747524270787835121154785e-07));
    _1857 = false;
    vec3 _1858;
    do
    {
        if (draw.environment.data[3].y <= 0.0)
        {
            _1857 = true;
            _1858 = draw.environment.data[1].xyz;
            break;
        }
        int _1859 = 0;
        vec3 _1860;
        for (;;)
        {
            bool _1877_ladder_break = false;
            do
            {
                if (!(_1859 < int(draw.environment.data[0].w)))
                {
                    _1877_ladder_break = true;
                    break;
                }
                int _1888 = 2 * _1859;
                int _1889 = 4 + _1888;
                if (draw.environment.data[_1889].w != 0.0)
                {
                    break;
                }
                if (length(draw.environment.data[22].xyz) > 0.0)
                {
                    _1860 = draw.environment.data[22].xyz;
                }
                else
                {
                    _1860 = draw.environment.data[_1889].xyz;
                }
                float _1912 = draw.environment.data[3].z * draw.environment.data[3].z;
                _1857 = true;
                _1858 = draw.environment.data[1].xyz + ((draw.environment.data[5 + _1888].xyz * draw.environment.data[3].y) * ((1.0 - _1912) / pow(max((1.0 + _1912) - ((2.0 * draw.environment.data[3].z) * dot(_1822, normalize(_1860))), 9.9999997473787516355514526367188e-05), 1.5)));
                _1877_ladder_break = true;
                break;
            } while(false);
            if (_1877_ladder_break)
            {
                break;
            }
            _1859++;
            continue;
        }
        if (_1857)
        {
            break;
        }
        _1857 = true;
        _1858 = draw.environment.data[1].xyz;
        break;
    } while(false);
    float _1848 = (draw.environment.data[20].w * length(garnet_varying0 - draw.environment.data[2].xyz)) * exp(clamp((-(garnet_varying0.y - draw.environment.data[21].x)) * draw.environment.data[21].y, -20.0, 20.0));
    entryPointParam_personFragment = vec4(mix(mix(((((_260 * light) * mix(_1751, vec3(1.0), vec3(sunBand))) + (highlight * 0.550000011920928955078125)) + ((((vec3(1.0, 0.7799999713897705078125, 0.449999988079071044921875) * step(0.449999988079071044921875, pow(1.0 - max(dot(_221, _308), 0.0), 3.0))) * 0.180000007152557373046875) * lit) * sunBand)) * (1.0 - ((0.2800000011920928955078125 * step(length(fract(vec2(_1783 - _1785, _1783 + _1785)) - vec2(0.5)), shade * 0.341000020503997802734375)) * shade)), _1858, vec3(1.0 - exp((-_1819) * _1819))), draw.environment.data[20].xyz, vec3(1.0 - exp((-_1848) * _1848))), 1.0);
}

