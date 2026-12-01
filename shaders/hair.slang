// Hair-card shading (`Paint.hair_cards`): alpha-tested strand strips in the
// toon look of person.slang.
//
// Vertex colour: rgb = linear hair albedo (the toon code's alpha is ignored).
// Strand texture in the base texture (linear RGBA8, root at v = 0): R =
// root-to-tip, G = strand brightness around 0.5, B = per-strand random,
// A = coverage.
import garnet.lighting;
import cel;

struct HairParameters {
    // The strand texture's height in texels, to lower the alpha cut on far
    // cards where a pixel spans many texels.
    [Label("Strand texture height")] float strandHeight;
};

[[vk::binding(9, 0)]] ConstantBuffer<HairParameters> parameters;

[shader("fragment")]
float4 hairFragment(Varyings input, bool front : SV_IsFrontFace) : SV_Target {
    float3 worldPosition = input.worldPosition;
    float2 texcoord = input.texcoord;
    float4 strands = base.Sample(texcoord);
    float3 dpdx = ddx(worldPosition);
    float3 dpdy = ddyUp(worldPosition);
    float2 dudx = ddx(texcoord);
    float2 dudy = ddyUp(texcoord);
    // Without mipmaps far cards would shimmer: as one pixel spans more texels,
    // lower the cut so the card reads as its average, fuller coverage.
    float footprint = sqrt(max(dot(dudx, dudx), dot(dudy, dudy))) * parameters.strandHeight;
    float cut = lerp(0.5, 0.2, smoothstep(1.5, 6.0, footprint));
    if (strands.a < cut) discard;
    float3 n = normalize(input.worldNormal);
    if (!front) n = -n;
    // Strand tangent: the surface direction of increasing v (root to tip), from
    // the screen-space derivatives of position and uv.
    float det = dudx.x * dudy.y - dudy.x * dudx.y;
    float3 strand = (dpdy * dudx.x - dpdx * dudy.x) * (det < 0.0 ? -1.0 : 1.0);
    strand = strand - n * dot(strand, n);
    strand = dot(strand, strand) > 1e-12 ? normalize(strand) : normalize(float3(0.0, -1.0, 0.0) - n * -n.y + float3(1e-4, 0.0, 0.0));
    float3 albedo = input.vertexColor.rgb * (0.7 + 0.6 * strands.g);
    albedo *= lerp(0.55, 1.0, smoothstep(0.0, 0.35, strands.r));
    float3 eye = normalize(garnetEyePosition() - worldPosition);
    float3 shifted = normalize(strand + n * ((strands.b - 0.5) * 0.5 - 0.1));
    float3 light = garnetAmbient();
    float3 highlight = float3(0.0);
    float sunBand = 0.0;
    for (int i = 0; i < garnetLightCount(); i++) {
        float3 direction;
        float3 radiance;
        garnetLight(i, worldPosition, direction, radiance);
        float lit = max(dot(n, direction), 0.0);
        if (i == 0) lit *= garnetShadowVisibility(worldPosition);
        float band = toonBand(9, lit);
        if (i == 0) sunBand = band;
        light += radiance * band;
        float3 h = normalize(direction + eye);
        float th = dot(shifted, h);
        float kk = pow(max(1.0 - th * th, 0.0), 90.0);
        highlight += radiance * (albedo * 1.6 + 0.07) * smoothstep(0.5, 0.6, kk) * 0.8 * step(0.5, band);
    }
    float3 rgb = albedo * light * toonShade(9, sunBand) + highlight * 0.55;
    float rim = pow(1.0 - abs(dot(n, eye)), 3.0);
    rgb += float3(1.0, 0.78, 0.45) * step(0.45, rim) * 0.18 * sunBand;
    float shade = 1.0 - sunBand;
    float dots = halftone(input.position.xy, shade * 0.55, 5.0);
    rgb *= 1.0 - 0.28 * dots * shade;
    return float4(garnetFog(rgb, worldPosition), 1.0);
}
