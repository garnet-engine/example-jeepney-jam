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

cbuffer HairParameters_std140 : register(b9, space0)
{
    float parameters_strandHeight : packoffset(c0);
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
static float2 input_texcoord;
static float3 input_worldNormal;
static float4 input_vertexColor;
static float4 entryPointParam_hairFragment;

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
    float4 entryPointParam_hairFragment : SV_Target0;
};

uint2 spvTextureSize(Texture2D<float4> Tex, uint Level, out uint Param)
{
    uint2 ret;
    Tex.GetDimensions(Level, ret.x, ret.y, Param);
    return ret;
}

void frag_main()
{
    bool _1503 = false;
    float4 _sampled = base.Sample(_base_sampler, input_texcoord);
    float3 _1079 = ddx(input_worldPosition);
    float3 _1086 = ddy(input_worldPosition);
    float2 _1089 = ddx(input_texcoord);
    float2 _1096 = ddy(input_texcoord);
    float2 _1093 = -_1096;
    if (_sampled.w < lerp(0.5f, 0.20000000298023223876953125f, smoothstep(1.5f, 6.0f, sqrt(max(dot(_1089, _1089), dot(_1093, _1093))) * parameters_strandHeight)))
    {
        discard;
    }
    float3 _125 = normalize(input_worldNormal);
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
    if (((_136 * _1093.y) - (_139 * _1089.y)) < 0.0f)
    {
        sunBand = -1.0f;
    }
    else
    {
        sunBand = 1.0f;
    }
    float3 strand_1 = (((-_1086) * _136) - (_1079 * _139)) * sunBand;
    float3 strand_2 = strand_1 - (n * dot(strand_1, n));
    float3 strand;
    if (dot(strand_2, strand_2) > 9.9999999600419720025001879548654e-13f)
    {
        strand = normalize(strand_2);
    }
    else
    {
        strand = normalize(float3(9.9999997473787516355514526367188e-05f, -1.0f, 0.0f) - (n * (-n.y)));
    }
    float3 albedo = (input_vertexColor.xyz * (0.699999988079071044921875f + (0.60000002384185791015625f * _sampled.y))) * lerp(0.550000011920928955078125f, 1.0f, smoothstep(0.0f, 0.3499999940395355224609375f, _sampled.x));
    float3 _241 = normalize(draw_environment.data[2].xyz - input_worldPosition);
    float3 _251 = normalize(strand + (n * (((_sampled.z - 0.5f) * 0.5f) - 0.100000001490116119384765625f)));
    sunBand = 0.0f;
    int i = 0;
    float3 light = draw_environment.data[0].xyz;
    float3 highlight = 0.0f.xxx;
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
        if (!(i < int(draw_environment.data[0].w)))
        {
            break;
        }
        int _1123 = 2 * i;
        int _1124 = 4 + _1123;
        bool _1129 = draw_environment.data[_1124].w > 0.0f;
        if (_1129)
        {
            _1119 = draw_environment.data[_1124].xyz - input_worldPosition;
        }
        else
        {
            _1119 = draw_environment.data[_1124].xyz;
        }
        float _1138 = max(length(_1119), 9.9999999747524270787835121154785e-07f);
        float3 direction = _1119 / _1138.xxx;
        if (_1129)
        {
            _1120 = max(1.0f - (_1138 / draw_environment.data[_1124].w), 0.0f);
        }
        else
        {
            _1120 = 1.0f;
        }
        if (dot(draw_spotCones.data[i].xyz, draw_spotCones.data[i].xyz) > 0.0f)
        {
            _1120 *= smoothstep(draw_spotCones.data[i].w, draw_environment.data[5 + _1123].w, dot(-direction, draw_spotCones.data[i].xyz));
        }
        float3 radiance = (draw_environment.data[5 + _1123].xyz * _1120) * _1120;
        float _370 = max(dot(n, direction), 0.0f);
        bool _372 = i == 0;
        if (_372)
        {
            do
            {
                if (draw_shadow.w == 1.0f)
                {
                    _1178 = true;
                }
                else
                {
                    _1178 = draw_shadow.w == 3.0f;
                }
                if (!_1178)
                {
                    _1177 = 1.0f;
                    break;
                }
                float4 _1204 = mul(draw_shadowView, float4(input_worldPosition, 1.0f));
                float _1206 = _1204.w;
                float3 _1208 = _1204.xyz / _1206.xxx;
                if (_1206 <= 0.0f)
                {
                    _1178 = true;
                }
                else
                {
                    float2 _1212 = abs(_1208.xy);
                    _1178 = any(bool2(_1212.x > 1.0f.xx.x, _1212.y > 1.0f.xx.y));
                }
                if (_1178)
                {
                    _1178 = true;
                }
                else
                {
                    _1178 = _1208.z < 0.0f;
                }
                if (_1178)
                {
                    _1178 = true;
                }
                else
                {
                    _1178 = _1208.z > 1.0f;
                }
                if (_1178)
                {
                    _1177 = 1.0f;
                    break;
                }
                float2 _1317 = (_1208.xy * float2(0.5f, -0.5f)) + 0.5f.xx;
                if (draw_options.z > 0.0f)
                {
                    _1312 = float2(_1317.x, 1.0f - _1317.y);
                }
                else
                {
                    _1312 = _1317;
                }
                uint _1336_dummy_parameter;
                uint2 _1336 = spvTextureSize(shadowImage, uint(0), _1336_dummy_parameter);
                float2 _1236 = 1.0f.xx / float2(float(_1336.x), float(_1336.y));
                if (draw_shadow.w == 3.0f)
                {
                    _1179 = 1;
                }
                else
                {
                    _1179 = 0;
                }
                int _1244 = -_1179;
                int _1180 = _1244;
                float _1181 = 0.0f;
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
                        if ((_1208.z - draw_shadow.x) > dot(shadowImage.SampleLevel(_shadowImage_sampler, _1312 + (float2(float(_1182), float(_1180)) * _1236), 0.0f).xyz, float3(1.0f, 0.0039215688593685626983642578125f, 1.5378700481960549950599670410156e-05f)))
                        {
                            _1183 = 1.0f;
                        }
                        else
                        {
                            _1183 = 0.0f;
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
                    _1181 = 9.0f;
                }
                else
                {
                    _1181 = 1.0f;
                }
                _1177 = 1.0f - ((draw_shadow.y * _1300) / _1181);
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
                _1360 = 0.100000001490116119384765625f;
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
                _1360 = 0.0350000001490116119384765625f;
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
                _1360 = 0.0199999995529651641845703125f;
                break;
            }
            _1360 = 0.0040000001899898052215576171875f;
            break;
        } while(false);
        float _1358 = (0.62000000476837158203125f * smoothstep(0.07999999821186065673828125f - _1360, 0.07999999821186065673828125f + _1360, lit)) + (0.37999999523162841796875f * smoothstep(0.4199999868869781494140625f - _1360, 0.4199999868869781494140625f + _1360, lit));
        if (_372)
        {
            sunBand = _1358;
        }
        float _723 = dot(_251, normalize(direction + _241));
        i++;
        light += (radiance * _1358);
        highlight += ((((radiance * ((albedo * 1.60000002384185791015625f) + 0.070000000298023223876953125f.xxx)) * smoothstep(0.5f, 0.60000002384185791015625f, pow(max(1.0f - (_723 * _723), 0.0f), 90.0f))) * 0.800000011920928955078125f) * step(0.5f, _1358));
        continue;
    }
    float3 _1397;
    do
    {
        if (false)
        {
            _1397 = float3(1.15999996662139892578125f, 0.86000001430511474609375f, 0.86000001430511474609375f);
            break;
        }
        if (false)
        {
            _1397 = float3(1.08000004291534423828125f, 0.939999997615814208984375f, 0.86000001430511474609375f);
            break;
        }
        if (true)
        {
            _1397 = float3(1.03999996185302734375f, 0.89999997615814208984375f, 1.10000002384185791015625f);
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
            _1397 = float3(0.86000001430511474609375f, 0.959999978542327880859375f, 1.2200000286102294921875f);
            break;
        }
        if (false)
        {
            _1397 = float3(0.939999997615814208984375f, 0.87999999523162841796875f, 1.2200000286102294921875f);
            break;
        }
        _1397 = float3(0.89999997615814208984375f, 0.920000016689300537109375f, 1.2000000476837158203125f);
        break;
    } while(false);
    float shade = 1.0f - sunBand;
    float2 _1427 = gl_FragCoord.xy * 0.20000000298023223876953125f.xx;
    float _1429 = _1427.x * 0.707099974155426025390625f;
    float _1431 = _1427.y * 0.707099974155426025390625f;
    float3 _1453 = input_worldPosition - draw_environment.data[2].xyz;
    float _1457 = length(_1453);
    float _1465 = (draw_environment.data[1].w * _1457) * exp(clamp((-(input_worldPosition.y - draw_environment.data[3].x)) * draw_environment.data[2].w, -20.0f, 20.0f));
    float3 _1468 = _1453 / max(_1457, 9.9999999747524270787835121154785e-07f).xxx;
    _1503 = false;
    float3 _1504;
    do
    {
        if (draw_environment.data[3].y <= 0.0f)
        {
            _1503 = true;
            _1504 = draw_environment.data[1].xyz;
            break;
        }
        int _1505 = 0;
        float3 _1506;
        for (;;)
        {
            bool _1523_ladder_break = false;
            do
            {
                if (!(_1505 < int(draw_environment.data[0].w)))
                {
                    _1523_ladder_break = true;
                    break;
                }
                int _1534 = 2 * _1505;
                int _1535 = 4 + _1534;
                if (draw_environment.data[_1535].w != 0.0f)
                {
                    break;
                }
                if (length(draw_environment.data[22].xyz) > 0.0f)
                {
                    _1506 = draw_environment.data[22].xyz;
                }
                else
                {
                    _1506 = draw_environment.data[_1535].xyz;
                }
                float _1558 = draw_environment.data[3].z * draw_environment.data[3].z;
                _1503 = true;
                _1504 = draw_environment.data[1].xyz + ((draw_environment.data[5 + _1534].xyz * draw_environment.data[3].y) * ((1.0f - _1558) / pow(max((1.0f + _1558) - ((2.0f * draw_environment.data[3].z) * dot(_1468, normalize(_1506))), 9.9999997473787516355514526367188e-05f), 1.5f)));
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
        _1504 = draw_environment.data[1].xyz;
        break;
    } while(false);
    float _1494 = (draw_environment.data[20].w * length(input_worldPosition - draw_environment.data[2].xyz)) * exp(clamp((-(input_worldPosition.y - draw_environment.data[21].x)) * draw_environment.data[21].y, -20.0f, 20.0f));
    entryPointParam_hairFragment = float4(lerp(lerp(((((albedo * light) * lerp(_1397, 1.0f.xxx, sunBand.xxx)) + (highlight * 0.550000011920928955078125f)) + (((float3(1.0f, 0.7799999713897705078125f, 0.449999988079071044921875f) * step(0.449999988079071044921875f, pow(1.0f - abs(dot(n, _241)), 3.0f))) * 0.180000007152557373046875f) * sunBand)) * (1.0f - ((0.2800000011920928955078125f * step(length(frac(float2(_1429 - _1431, _1429 + _1431)) - 0.5f.xx), shade * 0.341000020503997802734375f)) * shade)), _1504, (1.0f - exp((-_1465) * _1465)).xxx), draw_environment.data[20].xyz, (1.0f - exp((-_1494) * _1494)).xxx), 1.0f);
}

SPIRV_Cross_Output main(SPIRV_Cross_Input stage_input)
{
    gl_FragCoord = stage_input.gl_FragCoord;
    gl_FragCoord.w = 1.0 / gl_FragCoord.w;
    gl_FrontFacing = stage_input.gl_FrontFacing;
    input_worldPosition = stage_input.input_worldPosition;
    input_texcoord = stage_input.input_texcoord;
    input_worldNormal = stage_input.input_worldNormal;
    input_vertexColor = stage_input.input_vertexColor;
    frag_main();
    SPIRV_Cross_Output stage_output;
    stage_output.entryPointParam_hairFragment = entryPointParam_hairFragment;
    return stage_output;
}
