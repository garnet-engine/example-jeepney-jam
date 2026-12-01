// The cel shader for vehicles, stalls, buildings and props (`Paint.toon`,
// `Paint::UNIFIED`): wear marks from the procedural wear atlas in the base
// texture (R chips, G rust blooms, B grime, A scratches), world-space surface
// detail per finish, cel bands, hard highlights, a warm rim and halftone dots
// in the shade. Finish 10 is a lamp or sign that glows at night.
import garnet.lighting;
import cel;

struct ToonParameters {
    // How battered the surface is: 0 pristine .. 1 battered.
    [Range(0, 1)] [Label("Wear")] float wear;
    // The material class (Paint::Finish).
    [Range(0, 10)] [Label("Finish")] int finish;
    // Take albedo, finish and wear per vertex instead: rgb is the linear
    // albedo, alpha encodes (finish * 5 + wear level) / 64.
    [Label("Per-vertex paint")] bool perVertex;
};

[[vk::binding(9, 0)]] ConstantBuffer<ToonParameters> parameters;

// World-space surface detail for each finish, as a multiplier on albedo.
// `plane` is the surface's own 2D coordinates (planar projection on its
// dominant axis), `wall` is how vertical the surface is (1 = wall), `fine`
// fades high-frequency detail out with distance so it never shimmers.
float3 surfaceDetail(int finish, float2 plane, float3 world, float wall, float fine, float wear) {
    float m = 1.0;
    float3 tintShift = float3(1.0);
    if (finish == 6) {
        // Plaster: stipple, patched blotches and hairline cracks.
        m *= 1.0 + (celNoise(plane * 22.0) - 0.5) * 0.14 * fine;
        m *= 1.0 + (celNoise(plane * 0.7 + 4.0) - 0.5) * 0.22;
        float patchArea = step(0.68, celNoise(floor(plane * 1.6) + 11.0));
        m *= 1.0 - 0.07 * patchArea;
        float crack = smoothstep(0.018, 0.0, abs(celNoise(plane * 1.4 + 7.0) - 0.5)) * step(0.55, celNoise(plane * 0.35 + 2.0));
        m *= 1.0 - 0.38 * crack * fine;
    } else if (finish == 0) {
        // Paint: brush streaks and faded patches.
        m *= 1.0 + (celNoise(float2(plane.x * 2.0, plane.y * 18.0)) - 0.5) * 0.1 * fine;
        tintShift = lerp(float3(1.0), float3(1.06, 1.04, 0.98), smoothstep(0.55, 0.8, celNoise(plane * 0.9 + 3.0)));
    } else if (finish == 5) {
        // Wood: grain lines and plank seams.
        float grain = sin((plane.y + celNoise(plane * float2(0.8, 4.0)) * 0.6) * 55.0);
        m *= 1.0 + grain * 0.07 * fine;
        float seam = smoothstep(0.03, 0.0, abs(frac(plane.x * 3.5) - 0.5) - 0.47);
        m *= 1.0 - 0.3 * seam * fine;
    } else if (finish == 1) {
        // Corrugated and sheet metal: ridges catch the light in bands.
        m *= 1.0 + sin(plane.x * 26.0) * 0.09 * fine;
        m *= 1.0 + (celNoise(plane * 3.0) - 0.5) * 0.12;
    } else if (finish == 3) {
        // Cloth: a fine weave and soft folds.
        m *= 1.0 + sin(plane.x * 140.0) * sin(plane.y * 140.0) * 0.06 * fine;
        m *= 1.0 + (celNoise(plane * 2.5) - 0.5) * 0.12;
    } else if (finish == 7) {
        // Glass: dirty, streaky panes.
        m *= 1.0 + (celNoise(float2(plane.x * 6.0, plane.y * 0.8)) - 0.5) * 0.3;
    } else if (finish == 8) {
        // Plastic: scuffs.
        m *= 1.0 - 0.1 * smoothstep(0.7, 0.9, celNoise(plane * 9.0)) * fine;
    }
    if (finish != 4 && finish != 10) {
        // Water stains run down walls; grime and splashback gather near the ground.
        float streak = smoothstep(0.45, 0.85, celNoise(float2(plane.x * 2.6, world.y * 0.22)));
        m *= 1.0 - 0.16 * streak * wall * (0.5 + wear);
        m *= 1.0 - 0.22 * wall * smoothstep(0.7, 0.0, world.y);
    }
    return tintShift * m;
}

[shader("fragment")]
float4 toonFragment(Varyings input, bool front : SV_IsFrontFace) : SV_Target {
    float3 worldPosition = input.worldPosition;
    float wear = parameters.wear;
    int finish = parameters.finish;
    float3 albedo = draw.tint.rgb;
    if (parameters.perVertex) {
        int code = int(input.vertexColor.a * 64.0);
        finish = code / 5;
        wear = float(code - finish * 5) / 4.0;
        albedo = input.vertexColor.rgb;
    }
    float4 marks = base.Sample(input.texcoord);
    float bare = 0.0;
    float rust = 0.0;
    float grime = marks.b * wear;
    if (finish == 0 || finish == 5 || finish == 8) {
        float chip = smoothstep(0.86 - 0.2 * wear, 0.88 - 0.2 * wear, marks.r) * step(0.01, wear);
        float3 under = finish == 5 ? albedo * 0.55 : (finish == 8 ? albedo * 1.25 : float3(0.58, 0.60, 0.58));
        albedo = lerp(albedo, under, chip);
        bare = finish == 0 ? chip : 0.0;
        rust = finish == 0 ? smoothstep(0.62, 0.78, marks.g) * wear * (0.4 + chip) : 0.0;
    } else if (finish == 1) {
        rust = smoothstep(0.55, 0.75, marks.g) * wear;
        bare = 1.0;
    } else if (finish == 6) {
        float flake = smoothstep(0.84 - 0.18 * wear, 0.86 - 0.18 * wear, marks.r);
        albedo = lerp(albedo, albedo * float3(0.78, 0.76, 0.72), flake);
    } else if (finish == 2) {
        albedo = lerp(albedo, albedo * float3(1.05, 1.0, 0.85), marks.g * 0.5);
    }
    float nightGlow = clamp(garnetWind().w, 0.0, 1.0);
    float glowFactor = 0.0;
    if (finish == 10) {
        if (wear <= 0.1) {
            glowFactor = 1.0;
        } else if (wear <= 0.35) {
            glowFactor = smoothstep(0.05, 0.55, nightGlow);
        } else {
            glowFactor = smoothstep(0.15 + wear * 0.25, 0.72, nightGlow);
        }
    }
    if (finish != 10) {
        albedo = lerp(albedo, float3(0.48, 0.20, 0.08), clamp(rust, 0.0, 1.0) * 0.85);
        albedo *= 1.0 - 0.3 * clamp(grime, 0.0, 1.0);
        if (finish != 4 && finish != 7) {
            float scratch = smoothstep(0.86, 0.9, marks.a) * wear;
            albedo = lerp(albedo, albedo * 0.55, scratch);
        }
    }
    float3 n = normalize(input.worldNormal);
    if (!front) n = -n;
    float3 eyePosition = garnetEyePosition();
    float3 eye = normalize(eyePosition - worldPosition);
    if (finish != 10) {
        float3 an = abs(n);
        float2 plane = an.y > 0.7 ? worldPosition.xz : (an.x > an.z ? worldPosition.zy : worldPosition.xy);
        float fine = smoothstep(28.0, 6.0, length(eyePosition - worldPosition));
        albedo *= surfaceDetail(finish, plane, worldPosition, smoothstep(0.6, 0.2, an.y), fine, wear);
    }
    float3 light = garnetAmbient();
    float3 highlight = float3(0.0);
    float sunBand = 0.0;
    int shadeFinish = finish == 10 ? 7 : finish;
    for (int i = 0; i < garnetLightCount(); i++) {
        float3 direction;
        float3 radiance;
        garnetLight(i, worldPosition, direction, radiance);
        float lit = max(dot(n, direction), 0.0);
        if (i == 0) lit *= garnetShadowVisibility(worldPosition);
        float band = toonBand(shadeFinish, lit);
        if (i == 0) sunBand = band;
        light += radiance * band;
        float3 h = normalize(direction + eye);
        float spec = pow(max(dot(n, h), 0.0), shadeFinish == 2 ? 24.0 : 60.0);
        float shine = shadeFinish == 2 ? 1.0 : (shadeFinish == 7 ? 0.9 : bare * (1.0 - rust) * 0.8 + (shadeFinish == 8 ? 0.35 : 0.0));
        highlight += radiance * step(0.55, spec) * shine * (i == 0 ? step(0.5, band) : 1.0);
    }
    float3 rgb = albedo * light * toonShade(shadeFinish, sunBand) + highlight * 0.55;
    if (finish == 2) {
        float band = smoothstep(-0.05, 0.05, reflect(-eye, n).y);
        rgb = lerp(albedo * float3(0.32, 0.30, 0.34), albedo * float3(1.25, 1.2, 1.1), band) * (0.6 + 0.4 * sunBand) + highlight;
    }
    float rim = pow(1.0 - max(dot(n, eye), 0.0), 3.0);
    rgb += float3(1.0, 0.78, 0.45) * step(0.45, rim) * 0.18 * (finish == 4 ? 1.4 : 1.0) * sunBand;
    float shade = 1.0 - sunBand;
    float dots = halftone(input.position.xy, shade * (0.55 + 0.6 * clamp(grime, 0.0, 1.0)), 5.0);
    rgb *= 1.0 - 0.28 * dots * shade * (1.0 - glowFactor);
    if (glowFactor > 0.001) {
        rgb = lerp(rgb, albedo * (0.55 + 1.15 * glowFactor) + float3(0.08, 0.07, 0.04) * glowFactor, glowFactor);
    }
    return float4(garnetFog(rgb, worldPosition), 1.0);
}
