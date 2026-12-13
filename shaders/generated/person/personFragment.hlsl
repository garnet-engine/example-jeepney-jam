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

cbuffer PersonParameters_std140 : register(b9, space0)
{
    float parameters_bumpScale : packoffset(c0);
    float parameters_atlasWidth : packoffset(c0.y);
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
static float4 input_vertexColor;
static float3 input_worldNormal;
static float4 entryPointParam_personFragment;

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
    float4 entryPointParam_personFragment : SV_Target0;
};

uint2 spvTextureSize(Texture2D<float4> Tex, uint Level, out uint Param)
{
    uint2 ret;
    Tex.GetDimensions(Level, ret.x, ret.y, Param);
    return ret;
}

void frag_main()
{
    bool _1863 = false;
    int finish = int(input_vertexColor.w * 64.0f) / 5;
    bool skin = finish == 4;
    bool _96 = finish == 9;
    float4 _sampled = base.Sample(_base_sampler, input_texcoord);
    float3 _1258 = ddx(input_worldPosition);
    float3 _1265 = ddy(input_worldPosition);
    float2 _1268 = ddx(input_texcoord);
    float2 _1275 = ddy(input_texcoord);
    float2 _1272 = -_1275;
    float near = 1.0f - smoothstep(1.0f, 2.5f, sqrt(max(dot(_1268, _1268), dot(_1272, _1272))) * parameters_atlasWidth);
    float _161 = _sampled.x - 0.5f;
    float height = ((_161 * 0.006000000052154064178466796875f) * parameters_bumpScale) * near;
    float _1278 = ddx(height);
    float _1285 = ddy(height);
    float3 _191 = normalize(input_worldNormal);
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
    if (_206 < 0.0f)
    {
        sunBand = -1.0f;
    }
    else
    {
        sunBand = 1.0f;
    }
    float _218 = sunBand;
    float3 _221 = n;
    float3 _224 = normalize((_221 * abs(_206)) - (((_203 * _1278) + (cross(_202, _1258) * (-_1285))) * _218));
    float _230 = lerp(1.0f, _sampled.y, 0.3499999940395355224609375f + (0.64999997615814208984375f * near));
    float3 albedo;
    if (skin)
    {
        float red = _sampled.z;
        albedo = input_vertexColor.xyz * lerp(1.0f.xxx, lerp(float3(1.0f, 0.800000011920928955078125f, 0.7799999713897705078125f), float3(0.920000016689300537109375f, 0.62000000476837158203125f, 0.60000002384185791015625f), smoothstep(0.3499999940395355224609375f, 0.949999988079071044921875f, red).xxx), clamp(red * 1.60000002384185791015625f, 0.0f, 1.0f).xxx);
    }
    else
    {
        albedo = input_vertexColor.xyz;
    }
    float3 _263 = lerp(albedo * (0.819999992847442626953125f + (0.180000007152557373046875f * _230)), float3(0.0199999995529651641845703125f, 0.01200000010430812835693359375f, 0.00999999977648258209228515625f), _sampled.w.xxx);
    float3 _311 = normalize(draw_environment.data[2].xyz - input_worldPosition);
    float3 strand = float3(0.0f, 1.0f, 0.0f) - (_224 * _224.y);
    float3 _329 = normalize((strand + (cross(_224, float3(1.0f, 0.0f, 0.0f)) * (1.0f - min(dot(strand, strand) * 25.0f, 1.0f)))) + ((_224 * _161) * 1.2000000476837158203125f));
    if (skin)
    {
        n = float3(1.08000004291534423828125f, 0.9700000286102294921875f, 0.89999997615814208984375f);
    }
    else
    {
        n = 1.0f.xxx;
    }
    sunBand = 0.0f;
    int i = 0;
    float3 light = (draw_environment.data[0].xyz * _230) * n;
    float3 highlight = 0.0f.xxx;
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
        if (!(i < int(draw_environment.data[0].w)))
        {
            break;
        }
        int _1312 = 2 * i;
        int _1313 = 4 + _1312;
        bool _1318 = draw_environment.data[_1313].w > 0.0f;
        if (_1318)
        {
            _1308 = draw_environment.data[_1313].xyz - input_worldPosition;
        }
        else
        {
            _1308 = draw_environment.data[_1313].xyz;
        }
        float _1327 = max(length(_1308), 9.9999999747524270787835121154785e-07f);
        float3 direction = _1308 / _1327.xxx;
        if (_1318)
        {
            _1309 = max(1.0f - (_1327 / draw_environment.data[_1313].w), 0.0f);
        }
        else
        {
            _1309 = 1.0f;
        }
        if (dot(draw_spotCones.data[i].xyz, draw_spotCones.data[i].xyz) > 0.0f)
        {
            _1309 *= smoothstep(draw_spotCones.data[i].w, draw_environment.data[5 + _1312].w, dot(-direction, draw_spotCones.data[i].xyz));
        }
        float3 radiance = (draw_environment.data[5 + _1312].xyz * _1309) * _1309;
        float _458 = max(dot(_224, direction), 0.0f);
        bool _460 = i == 0;
        if (_460)
        {
            if (skin)
            {
                do
                {
                    if (draw_shadow.w == 1.0f)
                    {
                        _1538 = true;
                    }
                    else
                    {
                        _1538 = draw_shadow.w == 3.0f;
                    }
                    if (!_1538)
                    {
                        _1537 = 1.0f;
                        break;
                    }
                    float4 _1564 = mul(draw_shadowView, float4(input_worldPosition, 1.0f));
                    float _1566 = _1564.w;
                    float3 _1568 = _1564.xyz / _1566.xxx;
                    if (_1566 <= 0.0f)
                    {
                        _1538 = true;
                    }
                    else
                    {
                        float2 _1572 = abs(_1568.xy);
                        _1538 = any(bool2(_1572.x > 1.0f.xx.x, _1572.y > 1.0f.xx.y));
                    }
                    if (_1538)
                    {
                        _1538 = true;
                    }
                    else
                    {
                        _1538 = _1568.z < 0.0f;
                    }
                    if (_1538)
                    {
                        _1538 = true;
                    }
                    else
                    {
                        _1538 = _1568.z > 1.0f;
                    }
                    if (_1538)
                    {
                        _1537 = 1.0f;
                        break;
                    }
                    float2 _1677 = (_1568.xy * float2(0.5f, -0.5f)) + 0.5f.xx;
                    if (draw_options.z > 0.0f)
                    {
                        _1672 = float2(_1677.x, 1.0f - _1677.y);
                    }
                    else
                    {
                        _1672 = _1677;
                    }
                    uint _1696_dummy_parameter;
                    uint2 _1696 = spvTextureSize(shadowImage, uint(0), _1696_dummy_parameter);
                    float2 _1596 = 1.0f.xx / float2(float(_1696.x), float(_1696.y));
                    if (draw_shadow.w == 3.0f)
                    {
                        _1539 = 1;
                    }
                    else
                    {
                        _1539 = 0;
                    }
                    int _1604 = -_1539;
                    int _1540 = _1604;
                    float _1541 = 0.0f;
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
                            if ((_1568.z - draw_shadow.x) > dot(shadowImage.SampleLevel(_shadowImage_sampler, _1672 + (float2(float(_1542), float(_1540)) * _1596), 0.0f).xyz, float3(1.0f, 0.0039215688593685626983642578125f, 1.5378700481960549950599670410156e-05f)))
                            {
                                _1543 = 1.0f;
                            }
                            else
                            {
                                _1543 = 0.0f;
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
                        _1541 = 9.0f;
                    }
                    else
                    {
                        _1541 = 1.0f;
                    }
                    _1537 = 1.0f - ((draw_shadow.y * _1660) / _1541);
                    break;
                } while(false);
                lit = lerp(1.0f, _1537, 0.300000011920928955078125f);
            }
            else
            {
                do
                {
                    if (draw_shadow.w == 1.0f)
                    {
                        _1367 = true;
                    }
                    else
                    {
                        _1367 = draw_shadow.w == 3.0f;
                    }
                    if (!_1367)
                    {
                        _1366 = 1.0f;
                        break;
                    }
                    float4 _1393 = mul(draw_shadowView, float4(input_worldPosition, 1.0f));
                    float _1395 = _1393.w;
                    float3 _1397 = _1393.xyz / _1395.xxx;
                    if (_1395 <= 0.0f)
                    {
                        _1367 = true;
                    }
                    else
                    {
                        float2 _1401 = abs(_1397.xy);
                        _1367 = any(bool2(_1401.x > 1.0f.xx.x, _1401.y > 1.0f.xx.y));
                    }
                    if (_1367)
                    {
                        _1367 = true;
                    }
                    else
                    {
                        _1367 = _1397.z < 0.0f;
                    }
                    if (_1367)
                    {
                        _1367 = true;
                    }
                    else
                    {
                        _1367 = _1397.z > 1.0f;
                    }
                    if (_1367)
                    {
                        _1366 = 1.0f;
                        break;
                    }
                    float2 _1506 = (_1397.xy * float2(0.5f, -0.5f)) + 0.5f.xx;
                    if (draw_options.z > 0.0f)
                    {
                        _1501 = float2(_1506.x, 1.0f - _1506.y);
                    }
                    else
                    {
                        _1501 = _1506;
                    }
                    uint _1525_dummy_parameter;
                    uint2 _1525 = spvTextureSize(shadowImage, uint(0), _1525_dummy_parameter);
                    float2 _1425 = 1.0f.xx / float2(float(_1525.x), float(_1525.y));
                    if (draw_shadow.w == 3.0f)
                    {
                        _1368 = 1;
                    }
                    else
                    {
                        _1368 = 0;
                    }
                    int _1433 = -_1368;
                    int _1369 = _1433;
                    float _1370 = 0.0f;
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
                            if ((_1397.z - draw_shadow.x) > dot(shadowImage.SampleLevel(_shadowImage_sampler, _1501 + (float2(float(_1371), float(_1369)) * _1425), 0.0f).xyz, float3(1.0f, 0.0039215688593685626983642578125f, 1.5378700481960549950599670410156e-05f)))
                            {
                                _1372 = 1.0f;
                            }
                            else
                            {
                                _1372 = 0.0f;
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
                        _1370 = 9.0f;
                    }
                    else
                    {
                        _1370 = 1.0f;
                    }
                    _1366 = 1.0f - ((draw_shadow.y * _1489) / _1370);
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
                _1720 = 0.100000001490116119384765625f;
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
                _1720 = 0.0350000001490116119384765625f;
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
                _1720 = 0.0199999995529651641845703125f;
                break;
            }
            _1720 = 0.0040000001899898052215576171875f;
            break;
        } while(false);
        float _1718 = (0.62000000476837158203125f * smoothstep(0.07999999821186065673828125f - _1720, 0.07999999821186065673828125f + _1720, lit)) + (0.37999999523162841796875f * smoothstep(0.4199999868869781494140625f - _1720, 0.4199999868869781494140625f + _1720, lit));
        if (_460)
        {
            sunBand = _1718;
        }
        float3 _817 = light;
        float3 light_1 = _817 + (radiance * (_1718 * (0.85000002384185791015625f + (0.1500000059604644775390625f * _230))));
        float3 _821 = normalize(direction + _311);
        float _823 = max(dot(_224, _821), 0.0f);
        if (skin)
        {
            light = light_1 + (((radiance * float3(0.550000011920928955078125f, 0.1599999964237213134765625f, 0.07999999821186065673828125f)) * (smoothstep(0.0f, 0.100000001490116119384765625f, lit) * (1.0f - smoothstep(0.100000001490116119384765625f, 0.3400000035762786865234375f, lit)))) * 0.550000011920928955078125f);
            highlight += ((radiance * ((pow(_823, 12.0f) * 0.070000000298023223876953125f) + ((step(0.60000002384185791015625f, pow(_823, 48.0f)) * smoothstep(0.699999988079071044921875f, 0.949999988079071044921875f, _sampled.z)) * 0.5f))) * step(0.5f, _1718));
        }
        else
        {
            if (_96)
            {
                float _863 = dot(_329, _821);
                highlight_1 = highlight + ((((radiance * ((_263 * 1.60000002384185791015625f) + 0.070000000298023223876953125f.xxx)) * smoothstep(0.5f, 0.60000002384185791015625f, pow(max(1.0f - (_863 * _863), 0.0f), 90.0f))) * 0.800000011920928955078125f) * step(0.5f, _1718));
            }
            else
            {
                if (finish == 8)
                {
                    shine = 0.3499999940395355224609375f;
                }
                else
                {
                    if (finish == 2)
                    {
                        shine = 1.0f;
                    }
                    else
                    {
                        if (finish == 1)
                        {
                            shine = 0.800000011920928955078125f;
                        }
                        else
                        {
                            shine = 0.0f;
                        }
                    }
                }
                if (_460)
                {
                    _22 = step(0.5f, _1718);
                }
                else
                {
                    _22 = 1.0f;
                }
                highlight_1 = highlight + (((radiance * step(0.550000011920928955078125f, pow(_823, 60.0f))) * shine) * _22);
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
            _1757 = float3(1.15999996662139892578125f, 0.86000001430511474609375f, 0.86000001430511474609375f);
            break;
        }
        if (finish == 5)
        {
            _1757 = float3(1.08000004291534423828125f, 0.939999997615814208984375f, 0.86000001430511474609375f);
            break;
        }
        if (finish == 9)
        {
            _1757 = float3(1.03999996185302734375f, 0.89999997615814208984375f, 1.10000002384185791015625f);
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
            _1757 = float3(0.86000001430511474609375f, 0.959999978542327880859375f, 1.2200000286102294921875f);
            break;
        }
        if (finish == 3)
        {
            _1757 = float3(0.939999997615814208984375f, 0.87999999523162841796875f, 1.2200000286102294921875f);
            break;
        }
        _1757 = float3(0.89999997615814208984375f, 0.920000016689300537109375f, 1.2000000476837158203125f);
        break;
    } while(false);
    if (skin)
    {
        lit = 1.39999997615814208984375f;
    }
    else
    {
        lit = 1.0f;
    }
    float shade = 1.0f - sunBand;
    float2 _1787 = gl_FragCoord.xy * 0.20000000298023223876953125f.xx;
    float _1789 = _1787.x * 0.707099974155426025390625f;
    float _1791 = _1787.y * 0.707099974155426025390625f;
    float3 _1813 = input_worldPosition - draw_environment.data[2].xyz;
    float _1817 = length(_1813);
    float _1825 = (draw_environment.data[1].w * _1817) * exp(clamp((-(input_worldPosition.y - draw_environment.data[3].x)) * draw_environment.data[2].w, -20.0f, 20.0f));
    float3 _1828 = _1813 / max(_1817, 9.9999999747524270787835121154785e-07f).xxx;
    _1863 = false;
    float3 _1864;
    do
    {
        if (draw_environment.data[3].y <= 0.0f)
        {
            _1863 = true;
            _1864 = draw_environment.data[1].xyz;
            break;
        }
        int _1865 = 0;
        float3 _1866;
        for (;;)
        {
            bool _1883_ladder_break = false;
            do
            {
                if (!(_1865 < int(draw_environment.data[0].w)))
                {
                    _1883_ladder_break = true;
                    break;
                }
                int _1894 = 2 * _1865;
                int _1895 = 4 + _1894;
                if (draw_environment.data[_1895].w != 0.0f)
                {
                    break;
                }
                if (length(draw_environment.data[22].xyz) > 0.0f)
                {
                    _1866 = draw_environment.data[22].xyz;
                }
                else
                {
                    _1866 = draw_environment.data[_1895].xyz;
                }
                float _1918 = draw_environment.data[3].z * draw_environment.data[3].z;
                _1863 = true;
                _1864 = draw_environment.data[1].xyz + ((draw_environment.data[5 + _1894].xyz * draw_environment.data[3].y) * ((1.0f - _1918) / pow(max((1.0f + _1918) - ((2.0f * draw_environment.data[3].z) * dot(_1828, normalize(_1866))), 9.9999997473787516355514526367188e-05f), 1.5f)));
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
        _1864 = draw_environment.data[1].xyz;
        break;
    } while(false);
    float _1854 = (draw_environment.data[20].w * length(input_worldPosition - draw_environment.data[2].xyz)) * exp(clamp((-(input_worldPosition.y - draw_environment.data[21].x)) * draw_environment.data[21].y, -20.0f, 20.0f));
    entryPointParam_personFragment = float4(lerp(lerp(((((_263 * light) * lerp(_1757, 1.0f.xxx, sunBand.xxx)) + (highlight * 0.550000011920928955078125f)) + ((((float3(1.0f, 0.7799999713897705078125f, 0.449999988079071044921875f) * step(0.449999988079071044921875f, pow(1.0f - max(dot(_224, _311), 0.0f), 3.0f))) * 0.180000007152557373046875f) * lit) * sunBand)) * (1.0f - ((0.2800000011920928955078125f * step(length(frac(float2(_1789 - _1791, _1789 + _1791)) - 0.5f.xx), shade * 0.341000020503997802734375f)) * shade)), _1864, (1.0f - exp((-_1825) * _1825)).xxx), draw_environment.data[20].xyz, (1.0f - exp((-_1854) * _1854)).xxx), 1.0f);
}

SPIRV_Cross_Output main(SPIRV_Cross_Input stage_input)
{
    gl_FragCoord = stage_input.gl_FragCoord;
    gl_FragCoord.w = 1.0 / gl_FragCoord.w;
    gl_FrontFacing = stage_input.gl_FrontFacing;
    input_worldPosition = stage_input.input_worldPosition;
    input_texcoord = stage_input.input_texcoord;
    input_vertexColor = stage_input.input_vertexColor;
    input_worldNormal = stage_input.input_worldNormal;
    frag_main();
    SPIRV_Cross_Output stage_output;
    stage_output.entryPointParam_personFragment = entryPointParam_personFragment;
    return stage_output;
}
