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

cbuffer SkyParameters_std140 : register(b9, space0)
{
    float parameters_nightAmount : packoffset(c0);
    float parameters_sunVisibility : packoffset(c0.y);
    float parameters_clock : packoffset(c0.z);
};


static float4 gl_FragCoord;
static float3 input_worldPosition;
static float4 entryPointParam_skyFragment;

struct SPIRV_Cross_Input
{
    float3 input_worldPosition : TEXCOORD0;
    float3 garnet_link1 : TEXCOORD1;
    float2 garnet_link2 : TEXCOORD2;
    float4 garnet_link3 : TEXCOORD3;
    float3 garnet_link4 : TEXCOORD4;
    float2 garnet_link5 : TEXCOORD5;
    float2 garnet_link6 : TEXCOORD6;
    float2 garnet_link7 : TEXCOORD7;
    float4 garnet_link8 : TEXCOORD8;
    float4 garnet_link9 : TEXCOORD9;
    float4 garnet_link10 : TEXCOORD10;
    float4 gl_FragCoord : SV_Position;
};

struct SPIRV_Cross_Output
{
    float4 entryPointParam_skyFragment : SV_Target0;
};

void frag_main()
{
    bool _940 = false;
    float3 _59 = normalize(input_worldPosition - draw_environment.data[2].xyz);
    bool _893 = draw_environment.data[4].w > 0.0f;
    float3 _883;
    if (_893)
    {
        _883 = draw_environment.data[4].xyz - input_worldPosition;
    }
    else
    {
        _883 = draw_environment.data[4].xyz;
    }
    float _902 = max(length(_883), 9.9999999747524270787835121154785e-07f);
    float3 sunDir = _883 / _902.xxx;
    float _884;
    if (_893)
    {
        _884 = max(1.0f - (_902 / draw_environment.data[4].w), 0.0f);
    }
    else
    {
        _884 = 1.0f;
    }
    if (dot(draw_spotCones.data[0].xyz, draw_spotCones.data[0].xyz) > 0.0f)
    {
        _884 *= smoothstep(draw_spotCones.data[0].w, draw_environment.data[5].w, dot(-sunDir, draw_spotCones.data[0].xyz));
    }
    float3 _939 = (draw_environment.data[5].xyz * _884) * _884;
    _940 = false;
    float3 _941;
    do
    {
        if (draw_environment.data[3].y <= 0.0f)
        {
            _940 = true;
            _941 = draw_environment.data[1].xyz;
            break;
        }
        int _942 = 0;
        float3 _943;
        for (;;)
        {
            bool _960_ladder_break = false;
            do
            {
                if (!(_942 < int(draw_environment.data[0].w)))
                {
                    _960_ladder_break = true;
                    break;
                }
                int _971 = 2 * _942;
                int _972 = 4 + _971;
                if (draw_environment.data[_972].w != 0.0f)
                {
                    break;
                }
                if (length(draw_environment.data[22].xyz) > 0.0f)
                {
                    _943 = draw_environment.data[22].xyz;
                }
                else
                {
                    _943 = draw_environment.data[_972].xyz;
                }
                float _995 = draw_environment.data[3].z * draw_environment.data[3].z;
                _940 = true;
                _941 = draw_environment.data[1].xyz + ((draw_environment.data[5 + _971].xyz * draw_environment.data[3].y) * ((1.0f - _995) / pow(max((1.0f + _995) - ((2.0f * draw_environment.data[3].z) * dot(_59, normalize(_943))), 9.9999997473787516355514526367188e-05f), 1.5f)));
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
        _941 = draw_environment.data[1].xyz;
        break;
    } while(false);
    float _265 = clamp(parameters_nightAmount, 0.0f, 1.0f);
    float _268 = clamp(parameters_sunVisibility, 0.0f, 1.0f);
    float _1030 = clamp(_59.y, 0.0f, 1.0f);
    float3 _1038 = _939 / max(max(_939.x, _939.y), max(_939.z, 0.001000000047497451305389404296875f)).xxx;
    float _1040 = smoothstep(0.0f, 0.89999997615814208984375f, pow(_1030, 0.64999997615814208984375f));
    float _1045 = lerp(_1040, floor((_1040 * 6.0f) + 0.5f) * 0.16666667163372039794921875f, 0.449999988079071044921875f);
    float2 _1317 = gl_FragCoord.xy * 0.14285714924335479736328125f.xx;
    float _1318 = _1317.x;
    float _1319 = _1317.y;
    float3 _1064 = lerp(lerp(lerp(_941, draw_tint.xyz, _1045.xxx), _941 * float3(0.89999997615814208984375f, 0.839999973773956298828125f, 0.7599999904632568359375f), (((smoothstep(0.0f, 0.0350000001490116119384765625f, _1030) * smoothstep(0.20000000298023223876953125f, 0.0500000007450580596923828125f, _1030)) * (1.0f - (_265 * 0.699999988079071044921875f))) * 0.449999988079071044921875f).xxx), draw_tint.xyz * 0.800000011920928955078125f, (step(length(frac(float2(_1318 - _1319, _1318 + _1319) * 0.707099974155426025390625f) - 0.5f.xx), 0.62000000476837158203125f * sqrt(clamp(smoothstep(0.3499999940395355224609375f, 1.0f, _1045) * 0.449999988079071044921875f, 0.0f, 1.0f))) * 0.4000000059604644775390625f).xxx);
    bool _1023;
    if (_265 > 0.0199999995529651641845703125f)
    {
        _1023 = _1030 > 0.039999999105930328369140625f;
    }
    else
    {
        _1023 = false;
    }
    float3 _1024;
    if (_1023)
    {
        float2 _1080 = (_59.xz / (_1030 + 0.2199999988079071044921875f).xx) * 34.0f;
        float2 _1081 = floor(_1080);
        float _1337 = frac(sin(dot(_1081, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f);
        if (_1337 > 0.944999992847442626953125f)
        {
            if (_1337 > 0.980000019073486328125f)
            {
                _1024 = float3(1.0f, 0.939999997615814208984375f, 0.7599999904632568359375f);
            }
            else
            {
                _1024 = float3(0.87999999523162841796875f, 0.939999997615814208984375f, 1.0f);
            }
            _1024 = _1064 + ((_1024 * (((1.0f - smoothstep(0.02999999932944774627685546875f, 0.10999999940395355224609375f, length((frac(_1080) - 0.5f.xx) - ((float2(frac(sin(dot(_1081 + 7.099999904632568359375f.xx, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_1081 + 19.299999237060546875f.xx, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f)) - 0.5f.xx) * 0.550000011920928955078125f)))) * (smoothstep(0.1500000059604644775390625f, 0.819999992847442626953125f, _265) * smoothstep(0.039999999105930328369140625f, 0.2199999988079071044921875f, _1030))) * (0.64999997615814208984375f + (0.3499999940395355224609375f * sin((parameters_clock * (1.7999999523162841796875f + (_1337 * 3.0f))) + (_1337 * 40.0f)))))) * 1.14999997615814208984375f);
        }
        else
        {
            _1024 = _1064;
        }
        float _1123 = dot(_59, normalize(float3(0.36000001430511474609375f, 0.660000026226043701171875f, 0.560000002384185791015625f)));
        float _1124 = smoothstep(0.119999997317790985107421875f, 0.7200000286102294921875f, _265);
        float _1125 = smoothstep(0.89999997615814208984375f, 0.995999991893768310546875f, _1123);
        _1024 = lerp(lerp(_1024 + ((((float3(0.579999983310699462890625f, 0.7200000286102294921875f, 1.0f) * _1125) * _1125) * 0.449999988079071044921875f) * _1124), float3(0.07999999821186065673828125f, 0.0900000035762786865234375f, 0.1599999964237213134765625f), (smoothstep(0.995999991893768310546875f, 0.996699988842010498046875f, _1123) * _1124).xxx), float3(0.959999978542327880859375f, 0.9700000286102294921875f, 1.0f), (smoothstep(0.99720001220703125f, 0.9976999759674072265625f, _1123) * _1124).xxx);
    }
    else
    {
        _1024 = _1064;
    }
    if (_268 > 0.00999999977648258209228515625f)
    {
        float _1143 = dot(_59, sunDir);
        float _1144 = smoothstep(0.699999988079071044921875f, 1.0f, _1143);
        float3 _1153 = lerp(_1024, lerp(_1024, _1038, 0.550000011920928955078125f.xxx) + 0.07999999821186065673828125f.xxx, (((_1144 * _1144) * 0.75f) * _268).xxx);
        float3 _1154 = cross(sunDir, float3(0.0f, 1.0f, 0.0f));
        float3 _1158 = _1154 / max(length(_1154), 9.9999997473787516355514526367188e-05f).xxx;
        float _1160 = dot(_59, _1158);
        float _1161 = dot(_59, cross(_1158, sunDir));
        float _1166 = _1160 / ((abs(_1160) + abs(_1161)) + 9.9999997473787516355514526367188e-06f);
        float _1025;
        if (_1161 >= 0.0f)
        {
            _1025 = 1.0f - _1166;
        }
        else
        {
            _1025 = 3.0f + _1166;
        }
        _1024 = lerp(lerp(lerp(_1153, _1153 + (_1038 * 0.14000000059604644775390625f), (((step(0.5f, frac((_1025 * 5.0f) + (parameters_clock * 0.0040000001899898052215576171875f))) * smoothstep(0.819999992847442626953125f, 0.98500001430511474609375f, _1143)) * smoothstep(0.99849998950958251953125f, 0.992999970912933349609375f, _1143)) * _268).xxx), float3(0.070000000298023223876953125f, 0.0500000007450580596923828125f, 0.0900000035762786865234375f), (smoothstep(0.995500028133392333984375f, 0.996200025081634521484375f, _1143) * _268).xxx), lerp(float3(1.0f, 0.980000019073486328125f, 0.85000002384185791015625f), _1038, 0.25f.xxx), (smoothstep(0.996900022029876708984375f, 0.997399985790252685546875f, _1143) * _268).xxx);
    }
    float _1198 = smoothstep(0.004999999888241291046142578125f, 0.119999997317790985107421875f, _1030);
    float2 _1200 = _59.xz;
    float2 _1211 = ((_1200 / (_1030 + 0.07999999821186065673828125f).xx) * 1.5f) + float2(parameters_clock * 0.02999999932944774627685546875f, parameters_clock * 0.01200000010430812835693359375f);
    float2 _1213 = (_1211 * 0.300000011920928955078125f) + float2(11.0f, 3.0f);
    float2 _1352 = floor(_1213);
    float2 _1353 = frac(_1213);
    float2 _1358 = (_1353 * _1353) * (3.0f.xx - (_1353 * 2.0f));
    float _1362 = _1358.x;
    float _1220 = (0.560000002384185791015625f - (0.039999999105930328369140625f * _1198)) + (0.119999997317790985107421875f * (1.0f - smoothstep(0.300000011920928955078125f, 0.64999997615814208984375f, lerp(lerp(frac(sin(dot(_1352, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_1352 + float2(1.0f, 0.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _1362), lerp(frac(sin(dot(_1352 + float2(0.0f, 1.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_1352 + 1.0f.xx, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _1362), _1358.y))));
    float2 _1395 = _1211;
    int _1396 = 0;
    float _1397 = 0.550000011920928955078125f;
    float _1398 = 0.0f;
    for (;;)
    {
        if (!(_1396 < 4))
        {
            break;
        }
        float2 _1409 = _1395;
        float2 _1438 = floor(_1409);
        float2 _1439 = frac(_1409);
        float2 _1444 = (_1439 * _1439) * (3.0f.xx - (_1439 * 2.0f));
        float _1448 = _1444.x;
        float _1411 = _1397;
        _1395 = float2((_1409.x * 1.60000002384185791015625f) - (_1409.y * 1.2000000476837158203125f), (_1409.x * 1.2000000476837158203125f) + (_1409.y * 1.60000002384185791015625f)) + float2(3.099999904632568359375f, 7.69999980926513671875f);
        _1396++;
        _1397 = _1411 * 0.4699999988079071044921875f;
        _1398 += (_1411 * lerp(lerp(frac(sin(dot(_1438, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_1438 + float2(1.0f, 0.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _1448), lerp(frac(sin(dot(_1438 + float2(0.0f, 1.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_1438 + 1.0f.xx, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _1448), _1444.y));
        continue;
    }
    if (_1198 > 0.0f)
    {
        _1023 = _1398 > (_1220 - 0.0199999995529651641845703125f);
    }
    else
    {
        _1023 = false;
    }
    if (_1023)
    {
        float2 _1481 = _1211 - ((_1200 / max(length(_1200), 0.001000000047497451305389404296875f).xx) * 0.300000011920928955078125f);
        int _1482 = 0;
        float _1483 = 0.550000011920928955078125f;
        float _1484 = 0.0f;
        for (;;)
        {
            if (!(_1482 < 4))
            {
                break;
            }
            float2 _1495 = _1481;
            float2 _1524 = floor(_1495);
            float2 _1525 = frac(_1495);
            float2 _1530 = (_1525 * _1525) * (3.0f.xx - (_1525 * 2.0f));
            float _1534 = _1530.x;
            float _1497 = _1483;
            _1481 = float2((_1495.x * 1.60000002384185791015625f) - (_1495.y * 1.2000000476837158203125f), (_1495.x * 1.2000000476837158203125f) + (_1495.y * 1.60000002384185791015625f)) + float2(3.099999904632568359375f, 7.69999980926513671875f);
            _1482++;
            _1483 = _1497 * 0.4699999988079071044921875f;
            _1484 += (_1497 * lerp(lerp(frac(sin(dot(_1524, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_1524 + float2(1.0f, 0.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _1534), lerp(frac(sin(dot(_1524 + float2(0.0f, 1.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_1524 + 1.0f.xx, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _1534), _1530.y));
            continue;
        }
        float _1233 = _1398 - _1220;
        float _1238 = (0.60000002384185791015625f + ((_1398 - _1484) * 5.0f)) + (_1233 * 3.0f);
        float3 _1245 = lerp(lerp(float3(1.0f, 1.0f, 0.980000019073486328125f), _1038, 0.1500000059604644775390625f.xxx), lerp((draw_tint.xyz * 1.60000002384185791015625f) + float3(0.14000000059604644775390625f, 0.180000007152557373046875f, 0.2800000011920928955078125f), _941 * 1.10000002384185791015625f, 0.3499999940395355224609375f.xxx), _265.xxx);
        float3 _1250 = lerp(_1245, lerp(draw_tint.xyz, float3(0.5f, 0.5f, 0.7200000286102294921875f) * (1.0f - (0.64999997615814208984375f * _265)), 0.4000000059604644775390625f.xxx), 0.5f.xxx);
        float3 _1026;
        if (_1238 > 0.62000000476837158203125f)
        {
            _1026 = _1245;
        }
        else
        {
            if (_1238 > 0.3400000035762786865234375f)
            {
                _1026 = lerp(_1245, _1250, 0.4000000059604644775390625f.xxx);
            }
            else
            {
                _1026 = _1250;
            }
        }
        float2 _1570 = gl_FragCoord.xy * 0.20000000298023223876953125f.xx;
        float _1571 = _1570.x;
        float _1572 = _1570.y;
        float _1269 = 0.017999999225139617919921875f * _1198;
        _1024 = lerp(_1024, lerp(lerp(_1026, _1250 * 0.800000011920928955078125f, (step(length(frac(float2(_1571 - _1572, _1571 + _1572) * 0.707099974155426025390625f) - 0.5f.xx), 0.62000000476837158203125f * sqrt(clamp(clamp((0.5f - _1238) * 2.2000000476837158203125f, 0.0f, 1.0f), 0.0f, 1.0f))) * 0.60000002384185791015625f).xxx), float3(0.07999999821186065673828125f, 0.070000000298023223876953125f, 0.14000000059604644775390625f), ((1.0f - smoothstep(0.01200000010430812835693359375f + _1269, _1269 + 0.017999999225139617919921875f, _1233)) * 0.89999997615814208984375f).xxx), ((smoothstep(-0.0040000001899898052215576171875f, 0.0040000001899898052215576171875f, _1233) * _1198) * (1.0f - (0.2199999988079071044921875f * _265))).xxx);
    }
    float _1286 = _1211.x;
    float _1288 = _1211.y;
    float2 _1296 = float2((_1286 * 0.3499999940395355224609375f) + (_1288 * 0.20000000298023223876953125f), (_1288 * 3.5f) - (_1286 * 0.60000002384185791015625f)) + 40.0f.xx;
    float2 _1587 = floor(_1296);
    float2 _1588 = frac(_1296);
    float2 _1593 = (_1588 * _1588) * (3.0f.xx - (_1588 * 2.0f));
    float _1597 = _1593.x;
    entryPointParam_skyFragment = float4(lerp(_1024, lerp(_1024, lerp(1.0f.xxx, float3(0.319999992847442626953125f, 0.37999999523162841796875f, 0.579999983310699462890625f), _265.xxx), 0.3499999940395355224609375f.xxx), ((((step(0.7799999713897705078125f, lerp(lerp(frac(sin(dot(_1587, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_1587 + float2(1.0f, 0.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _1597), lerp(frac(sin(dot(_1587 + float2(0.0f, 1.0f), float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), frac(sin(dot(_1587 + 1.0f.xx, float2(127.09999847412109375f, 311.70001220703125f))) * 43758.546875f), _1597), _1593.y)) * _1198) * step(_1398, _1220 - 0.0199999995529651641845703125f)) * 0.800000011920928955078125f) * (1.0f - (0.550000011920928955078125f * _265))).xxx), 1.0f);
}

SPIRV_Cross_Output main(SPIRV_Cross_Input stage_input)
{
    gl_FragCoord = stage_input.gl_FragCoord;
    gl_FragCoord.w = 1.0 / gl_FragCoord.w;
    input_worldPosition = stage_input.input_worldPosition;
    frag_main();
    SPIRV_Cross_Output stage_output;
    stage_output.entryPointParam_skyFragment = entryPointParam_skyFragment;
    return stage_output;
}
