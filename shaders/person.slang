// Character shading (`Paint.person`): the toon look of toon.slang plus a
// per-model detail atlas in the base texture.
//
// Vertex colour: rgb = linear albedo, a = (finish * 5 + wear) / 64 as in toon.
// Atlas (linear RGBA8): R = height, 0.5 + h / 6 mm; G = ambient occlusion;
// B = redness (~0.3 blush, 1 lips); A = painted ink.
import garnet.lighting;
import cel;

struct PersonParameters {
    // Strength of the atlas height relief (1 = the authored millimetres).
    [Range(0, 4)] [Label("Bump scale")] float bumpScale;
    // The detail atlas width in texels, to fade the bump where a pixel spans
    // more than about two texels.
    [Label("Atlas width")] float atlasWidth;
};

[[vk::binding(9, 0)]] ConstantBuffer<PersonParameters> parameters;

[shader("fragment")]
float4 personFragment(Varyings input, bool front : SV_IsFrontFace) : SV_Target {
    float3 worldPosition = input.worldPosition;
    float2 texcoord = input.texcoord;
    int code = int(input.vertexColor.a * 64.0);
    int finish = code / 5;
    float3 albedo = input.vertexColor.rgb;
    bool skin = finish == 4;
    bool hair = finish == 9;
    float4 detail = base.Sample(texcoord);
    // Bump from the height channel (Mikkelsen 2010, surface gradient from screen derivatives).
    // Fades out where one pixel covers more than ~2 texels: without mipmaps the derivatives turn to noise.
    float3 dpdx = ddx(worldPosition);
    float3 dpdy = ddyUp(worldPosition);
    float2 dudx = ddx(texcoord);
    float2 dudy = ddyUp(texcoord);
    float footprint = sqrt(max(dot(dudx, dudx), dot(dudy, dudy))) * parameters.atlasWidth;
    float near = 1.0 - smoothstep(1.0, 2.5, footprint);
    float height = (detail.r - 0.5) * 0.006 * parameters.bumpScale * near;
    float hx = ddx(height);
    float hy = ddyUp(height);
    float3 n = normalize(input.worldNormal);
    if (!front) n = -n;
    float3 r1 = cross(dpdy, n);
    float3 r2 = cross(n, dpdx);
    float det = dot(dpdx, r1);
    float3 surfaceGradient = (det < 0.0 ? -1.0 : 1.0) * (hx * r1 + hy * r2);
    n = normalize(abs(det) * n - surfaceGradient);
    // Ambient occlusion, redness and ink.
    float ao = lerp(1.0, detail.g, 0.35 + 0.65 * near);
    if (skin) {
        float red = detail.b;
        float3 tone = lerp(float3(1.0, 0.80, 0.78), float3(0.92, 0.62, 0.60), smoothstep(0.35, 0.95, red));
        albedo *= lerp(float3(1.0), tone, clamp(red * 1.6, 0.0, 1.0));
    }
    albedo *= 0.82 + 0.18 * ao;
    albedo = lerp(albedo, float3(0.020, 0.012, 0.010), detail.a);
    float3 eye = normalize(garnetEyePosition() - worldPosition);
    // Hair strands run down the head: world up projected onto the surface, nudged by the
    // height channel so the highlight band breaks along strands.
    float3 strand = float3(0.0, 1.0, 0.0) - n * n.y;
    strand = strand + (1.0 - min(dot(strand, strand) * 25.0, 1.0)) * cross(n, float3(1.0, 0.0, 0.0));
    strand = normalize(strand + n * (detail.r - 0.5) * 1.2);
    // Skin warms the sky's ambient a little (light scattered under the skin),
    // so fair skin in shade reads warm rather than grey.
    float3 light = garnetAmbient() * ao * (skin ? float3(1.08, 0.97, 0.9) : float3(1.0));
    float3 highlight = float3(0.0);
    float sunBand = 0.0;
    for (int i = 0; i < garnetLightCount(); i++) {
        float3 direction;
        float3 radiance;
        garnetLight(i, worldPosition, direction, radiance);
        float lit = max(dot(n, direction), 0.0);
        // Skin takes cast shadow only lightly: a character's own shadow map on
        // a curved face breaks into blotches (acne), as toon games avoid.
        if (i == 0) lit *= skin ? lerp(1.0, garnetShadowVisibility(worldPosition), 0.3) : garnetShadowVisibility(worldPosition);
        float band = toonBand(finish, lit);
        if (i == 0) sunBand = band;
        float direct = band * (0.85 + 0.15 * ao);
        light += radiance * direct;
        float3 h = normalize(direction + eye);
        float nh = max(dot(n, h), 0.0);
        if (skin) {
            // Light bleeding through at the terminator, and a faint broad sheen; lips glint.
            float terminator = smoothstep(0.0, 0.1, lit) * (1.0 - smoothstep(0.1, 0.34, lit));
            light += radiance * float3(0.55, 0.16, 0.08) * terminator * 0.55;
            float lips = smoothstep(0.7, 0.95, detail.b);
            highlight += radiance * (pow(nh, 12.0) * 0.07 + step(0.6, pow(nh, 48.0)) * lips * 0.5) * step(0.5, band);
        } else if (hair) {
            float th = dot(strand, h);
            float kk = pow(max(1.0 - th * th, 0.0), 90.0);
            highlight += radiance * (albedo * 1.6 + 0.07) * smoothstep(0.5, 0.6, kk) * 0.8 * step(0.5, band);
        } else {
            float spec = pow(nh, 60.0);
            float shine = finish == 8 ? 0.35 : (finish == 2 ? 1.0 : (finish == 1 ? 0.8 : 0.0));
            highlight += radiance * step(0.55, spec) * shine * (i == 0 ? step(0.5, band) : 1.0);
        }
    }
    float3 rgb = albedo * light * toonShade(finish, sunBand) + highlight * 0.55;
    float rim = pow(1.0 - max(dot(n, eye), 0.0), 3.0);
    rgb += float3(1.0, 0.78, 0.45) * step(0.45, rim) * 0.18 * (skin ? 1.4 : 1.0) * sunBand;
    float shade = 1.0 - sunBand;
    float dots = halftone(input.position.xy, shade * 0.55, 5.0);
    rgb *= 1.0 - 0.28 * dots * shade;
    return float4(garnetFog(rgb, worldPosition), 1.0);
}
