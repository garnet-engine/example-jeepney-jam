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
    float strandHeight;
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
in vec3 garnet_varying1;
in vec4 garnet_varying3;
layout(location = 0) out vec4 entryPointParam_hairFragment;

mat4 spvWorkaroundRowMajor(mat4 wrap) { return wrap; }

void main()
{
    bool _1499 = false;
    vec4 _sampled = texture(garnet_sampler0, garnet_varying2);
    vec3 _1077 = dFdx(garnet_varying0);
    vec3 _1083 = dFdy(garnet_varying0);
    vec2 _1086 = dFdx(garnet_varying2);
    vec2 _1092 = dFdy(garnet_varying2);
    if (_sampled.w < mix(0.5, 0.20000000298023223876953125, smoothstep(1.5, 6.0, sqrt(max(dot(_1086, _1086), dot(_1092, _1092))) * parameters.strandHeight)))
    {
        discard;
    }
    vec3 _123 = normalize(garnet_varying1);
    vec3 n;
    if (!gl_FrontFacing)
    {
        n = -_123;
    }
    else
    {
        n = _123;
    }
    float _134 = _1086.x;
    float _137 = _1092.x;
    float sunBand;
    if (((_134 * _1092.y) - (_137 * _1086.y)) < 0.0)
    {
        sunBand = -1.0;
    }
    else
    {
        sunBand = 1.0;
    }
    vec3 strand_1 = ((_1083 * _134) - (_1077 * _137)) * sunBand;
    vec3 strand_2 = strand_1 - (n * dot(strand_1, n));
    vec3 strand;
    if (dot(strand_2, strand_2) > 9.9999999600419720025001879548654e-13)
    {
        strand = normalize(strand_2);
    }
    else
    {
        strand = normalize(vec3(9.9999997473787516355514526367188e-05, -1.0, 0.0) - (n * (-n.y)));
    }
    vec3 albedo = (garnet_varying3.xyz * (0.699999988079071044921875 + (0.60000002384185791015625 * _sampled.y))) * mix(0.550000011920928955078125, 1.0, smoothstep(0.0, 0.3499999940395355224609375, _sampled.x));
    vec3 _239 = normalize(draw.environment.data[2].xyz - garnet_varying0);
    vec3 _249 = normalize(strand + (n * (((_sampled.z - 0.5) * 0.5) - 0.100000001490116119384765625)));
    sunBand = 0.0;
    int i = 0;
    vec3 light = draw.environment.data[0].xyz;
    vec3 highlight = vec3(0.0);
    float lit;
    vec3 _1115;
    float _1116;
    float _1173;
    bool _1174;
    int _1175;
    float _1179;
    vec2 _1308;
    float _1356;
    bool _1357;
    for (;;)
    {
        if (!(i < int(draw.environment.data[0].w)))
        {
            break;
        }
        int _1119 = 2 * i;
        int _1120 = 4 + _1119;
        bool _1125 = draw.environment.data[_1120].w > 0.0;
        if (_1125)
        {
            _1115 = draw.environment.data[_1120].xyz - garnet_varying0;
        }
        else
        {
            _1115 = draw.environment.data[_1120].xyz;
        }
        float _1134 = max(length(_1115), 9.9999999747524270787835121154785e-07);
        vec3 direction = _1115 / vec3(_1134);
        if (_1125)
        {
            _1116 = max(1.0 - (_1134 / draw.environment.data[_1120].w), 0.0);
        }
        else
        {
            _1116 = 1.0;
        }
        if (dot(draw.spotCones.data[i].xyz, draw.spotCones.data[i].xyz) > 0.0)
        {
            _1116 *= smoothstep(draw.spotCones.data[i].w, draw.environment.data[5 + _1119].w, dot(-direction, draw.spotCones.data[i].xyz));
        }
        vec3 radiance = (draw.environment.data[5 + _1119].xyz * _1116) * _1116;
        float _368 = max(dot(n, direction), 0.0);
        bool _370 = i == 0;
        if (_370)
        {
            do
            {
                if (draw.shadow.w == 1.0)
                {
                    _1174 = true;
                }
                else
                {
                    _1174 = draw.shadow.w == 3.0;
                }
                if (!_1174)
                {
                    _1173 = 1.0;
                    break;
                }
                vec4 _1200 = vec4(garnet_varying0, 1.0) * spvWorkaroundRowMajor(draw.shadowView);
                float _1202 = _1200.w;
                vec3 _1204 = _1200.xyz / vec3(_1202);
                if (_1202 <= 0.0)
                {
                    _1174 = true;
                }
                else
                {
                    _1174 = any(greaterThan(abs(_1204.xy), vec2(1.0)));
                }
                if (_1174)
                {
                    _1174 = true;
                }
                else
                {
                    _1174 = _1204.z < 0.0;
                }
                if (_1174)
                {
                    _1174 = true;
                }
                else
                {
                    _1174 = _1204.z > 1.0;
                }
                if (_1174)
                {
                    _1173 = 1.0;
                    break;
                }
                vec2 _1313 = (_1204.xy * vec2(0.5, -0.5)) + vec2(0.5);
                if (draw.options.z > 0.0)
                {
                    _1308 = vec2(_1313.x, 1.0 - _1313.y);
                }
                else
                {
                    _1308 = _1313;
                }
                uvec2 _1332 = uvec2(textureSize(garnet_sampler1, 0));
                vec2 _1232 = vec2(1.0) / vec2(float(_1332.x), float(_1332.y));
                if (draw.shadow.w == 3.0)
                {
                    _1175 = 1;
                }
                else
                {
                    _1175 = 0;
                }
                int _1240 = -_1175;
                int _1176 = _1240;
                float _1177 = 0.0;
                for (;;)
                {
                    if (!(_1176 <= _1175))
                    {
                        break;
                    }
                    int _1178 = _1240;
                    for (;;)
                    {
                        if (!(_1178 <= _1175))
                        {
                            break;
                        }
                        if ((_1204.z - draw.shadow.x) > dot(textureLod(garnet_sampler1, _1308 + (vec2(float(_1178), float(_1176)) * _1232), 0.0).xyz, vec3(1.0, 0.0039215688593685626983642578125, 1.5378700481960549950599670410156e-05)))
                        {
                            _1179 = 1.0;
                        }
                        else
                        {
                            _1179 = 0.0;
                        }
                        _1178++;
                        _1177 += _1179;
                        continue;
                    }
                    _1176++;
                    continue;
                }
                float _1296 = _1177;
                if (_1175 == 1)
                {
                    _1177 = 9.0;
                }
                else
                {
                    _1177 = 1.0;
                }
                _1173 = 1.0 - ((draw.shadow.y * _1296) / _1177);
                break;
            } while(false);
            lit = _368 * _1173;
        }
        else
        {
            lit = _368;
        }
        do
        {
            if (false)
            {
                _1356 = 0.100000001490116119384765625;
                break;
            }
            if (false)
            {
                _1357 = true;
            }
            else
            {
                _1357 = false;
            }
            if (_1357)
            {
                _1356 = 0.0350000001490116119384765625;
                break;
            }
            if (false)
            {
                _1357 = true;
            }
            else
            {
                _1357 = false;
            }
            if (_1357)
            {
                _1357 = true;
            }
            else
            {
                _1357 = false;
            }
            if (_1357)
            {
                _1356 = 0.0199999995529651641845703125;
                break;
            }
            _1356 = 0.0040000001899898052215576171875;
            break;
        } while(false);
        float _1354 = (0.62000000476837158203125 * smoothstep(0.07999999821186065673828125 - _1356, 0.07999999821186065673828125 + _1356, lit)) + (0.37999999523162841796875 * smoothstep(0.4199999868869781494140625 - _1356, 0.4199999868869781494140625 + _1356, lit));
        if (_370)
        {
            sunBand = _1354;
        }
        float _721 = dot(_249, normalize(direction + _239));
        i++;
        light += (radiance * _1354);
        highlight += ((((radiance * ((albedo * 1.60000002384185791015625) + vec3(0.070000000298023223876953125))) * smoothstep(0.5, 0.60000002384185791015625, pow(max(1.0 - (_721 * _721), 0.0), 90.0))) * 0.800000011920928955078125) * step(0.5, _1354));
        continue;
    }
    vec3 _1393;
    do
    {
        if (false)
        {
            _1393 = vec3(1.15999996662139892578125, 0.86000001430511474609375, 0.86000001430511474609375);
            break;
        }
        if (false)
        {
            _1393 = vec3(1.08000004291534423828125, 0.939999997615814208984375, 0.86000001430511474609375);
            break;
        }
        if (true)
        {
            _1393 = vec3(1.03999996185302734375, 0.89999997615814208984375, 1.10000002384185791015625);
            break;
        }
        bool _1394;
        if (false)
        {
            _1394 = true;
        }
        else
        {
            _1394 = false;
        }
        if (_1394)
        {
            _1393 = vec3(0.86000001430511474609375, 0.959999978542327880859375, 1.2200000286102294921875);
            break;
        }
        if (false)
        {
            _1393 = vec3(0.939999997615814208984375, 0.87999999523162841796875, 1.2200000286102294921875);
            break;
        }
        _1393 = vec3(0.89999997615814208984375, 0.920000016689300537109375, 1.2000000476837158203125);
        break;
    } while(false);
    float shade = 1.0 - sunBand;
    vec2 _1423 = gl_FragCoord.xy * vec2(0.20000000298023223876953125);
    float _1425 = _1423.x * 0.707099974155426025390625;
    float _1427 = _1423.y * 0.707099974155426025390625;
    vec3 _1449 = garnet_varying0 - draw.environment.data[2].xyz;
    float _1453 = length(_1449);
    float _1461 = (draw.environment.data[1].w * _1453) * exp(clamp((-(garnet_varying0.y - draw.environment.data[3].x)) * draw.environment.data[2].w, -20.0, 20.0));
    vec3 _1464 = _1449 / vec3(max(_1453, 9.9999999747524270787835121154785e-07));
    _1499 = false;
    vec3 _1500;
    do
    {
        if (draw.environment.data[3].y <= 0.0)
        {
            _1499 = true;
            _1500 = draw.environment.data[1].xyz;
            break;
        }
        int _1501 = 0;
        vec3 _1502;
        for (;;)
        {
            bool _1519_ladder_break = false;
            do
            {
                if (!(_1501 < int(draw.environment.data[0].w)))
                {
                    _1519_ladder_break = true;
                    break;
                }
                int _1530 = 2 * _1501;
                int _1531 = 4 + _1530;
                if (draw.environment.data[_1531].w != 0.0)
                {
                    break;
                }
                if (length(draw.environment.data[22].xyz) > 0.0)
                {
                    _1502 = draw.environment.data[22].xyz;
                }
                else
                {
                    _1502 = draw.environment.data[_1531].xyz;
                }
                float _1554 = draw.environment.data[3].z * draw.environment.data[3].z;
                _1499 = true;
                _1500 = draw.environment.data[1].xyz + ((draw.environment.data[5 + _1530].xyz * draw.environment.data[3].y) * ((1.0 - _1554) / pow(max((1.0 + _1554) - ((2.0 * draw.environment.data[3].z) * dot(_1464, normalize(_1502))), 9.9999997473787516355514526367188e-05), 1.5)));
                _1519_ladder_break = true;
                break;
            } while(false);
            if (_1519_ladder_break)
            {
                break;
            }
            _1501++;
            continue;
        }
        if (_1499)
        {
            break;
        }
        _1499 = true;
        _1500 = draw.environment.data[1].xyz;
        break;
    } while(false);
    float _1490 = (draw.environment.data[20].w * length(garnet_varying0 - draw.environment.data[2].xyz)) * exp(clamp((-(garnet_varying0.y - draw.environment.data[21].x)) * draw.environment.data[21].y, -20.0, 20.0));
    entryPointParam_hairFragment = vec4(mix(mix(((((albedo * light) * mix(_1393, vec3(1.0), vec3(sunBand))) + (highlight * 0.550000011920928955078125)) + (((vec3(1.0, 0.7799999713897705078125, 0.449999988079071044921875) * step(0.449999988079071044921875, pow(1.0 - abs(dot(n, _239)), 3.0))) * 0.180000007152557373046875) * sunBand)) * (1.0 - ((0.2800000011920928955078125 * step(length(fract(vec2(_1425 - _1427, _1425 + _1427)) - vec2(0.5)), shade * 0.341000020503997802734375)) * shade)), _1500, vec3(1.0 - exp((-_1461) * _1461))), draw.environment.data[20].xyz, vec3(1.0 - exp((-_1490) * _1490))), 1.0);
}

