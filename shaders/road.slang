// The road surface (`Paint.road`): procedural asphalt per location style
// (patches, trenches, cracks, tar snakes, potholes, oil, manholes, grates,
// kerbside sand or grime, lane markings), cel lit with a hard sun band, a
// gloss glint, street-lamp pools at night and halftone dots in the shade.
// texcoord is (lateral metres from the centreline, distance along the road).
import garnet.lighting;
import cel;

struct RoadParameters {
    // Location style: 0 = Barangay, 1 = Coastal, 2 = Makati.
    [Range(0, 2)] [Label("Style")] int style;
    // Half the road's width in metres; 0.5 or less means the default 5.25.
    [Range(0, 12)] [Label("Half width")] float halfWidth;
};

[[vk::binding(9, 0)]] ConstantBuffer<RoadParameters> parameters;

float2 celHash2(float2 p) { return float2(celHash(p), celHash(p + float2(17.3, 41.9))); }

// Signed distance to a box centred at c with half extents b.
float boxDistance(float2 p, float2 c, float2 b) {
    float2 d = abs(p - c) - b;
    return length(max(d, float2(0.0))) + min(max(d.x, d.y), 0.0);
}
// 1 within `w` of zero, softened by the pixel footprint `aa` and faded once
// the line is thinner than a pixel, so far lines dissolve instead of crawling.
float inkLine(float x, float w, float aa) {
    return (1.0 - smoothstep(w - aa, w + aa, x)) * min(1.0, w / aa);
}
// Rotated screen dots for comic shading; `amount` 0..1 grows them.
float roadDots(float2 frag, float amount) {
    float2 cell = frag / 5.0;
    float2 r = float2(cell.x - cell.y, cell.x + cell.y) * 0.7071;
    return step(length(frac(r) - 0.5), 0.6 * sqrt(clamp(amount, 0.0, 1.0)));
}
// Distance to the edges of a cell pattern, for alligator cracking.
float cellEdges(float2 p) {
    float2 i = floor(p), f = frac(p);
    float first = 8.0, second = 8.0;
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            float2 o = float2(float(x), float(y));
            float2 q = o + 0.15 + 0.7 * celHash2(i + o) - f;
            float d = dot(q, q);
            if (d < first) { second = first; first = d; } else if (d < second) { second = d; }
        }
    }
    return sqrt(second) - sqrt(first);
}

// Albedo of the asphalt at p (rgb) and how glossy it is (a). `d` is the
// distance from the eye, `frag` the pixel for halftone grime.
// `style`: 0 = Barangay, 1 = Coastal, 2 = Makati.
float4 roadAlbedo(float2 p, float3 asphaltTint, float d, float2 frag, int style, float halfWidth) {
    // Wrap the distance so the hashes keep float precision on long runs; 840 is
    // a multiple of every cell length below.
    p.y = p.y - floor(p.y / 840.0) * 840.0;
    float fine = 1.0 - smoothstep(5.0, 16.0, d);
    float mid = 1.0 - smoothstep(16.0, 55.0, d);
    float far = 1.0 - smoothstep(45.0, 120.0, d);
    float aa = 0.003 + 0.0035 * d;
    float ax = abs(p.x);
    float side = p.x < 0.0 ? -1.0 : 1.0;
    float gloss = 0.0;

    // Big blotchy tone, banded for the cel look.
    float blot = celNoise(p * float2(0.3, 0.18)) * 0.6 + celNoise(p * 0.9 + 5.0) * 0.4;
    float tone = lerp(blot, floor(blot * 4.0) / 4.0, 0.7);
    float toneAmp = style == 2 ? 0.14 : 0.26;
    float3 col = asphaltTint * ((1.0 - toneAmp * 0.5) + toneAmp * tone);

    // Wheel tracks: polished darker bands where the tyres run.
    float t1 = style == 2 ? 1.85 : 1.85;
    float t2 = style == 2 ? 5.25 : 3.35;
    float track = max(1.0 - smoothstep(0.18, 0.45, abs(ax - t1)), 1.0 - smoothstep(0.18, 0.45, abs(ax - t2)));
    track *= 0.65 + 0.35 * celNoise(float2(p.x * 2.0, p.y * 0.12));
    col = lerp(col, asphaltTint * float3(0.74, 0.74, 0.78), track * (style == 2 ? 0.38 : 0.6));
    gloss += track * (style == 2 ? 0.50 : 0.35);

    // Aggregate: pale and dark stones, rubbed smooth in the tracks.
    float2 gp = p * 13.0;
    float2 gi = floor(gp);
    float2 gf = frac(gp) - 0.5 - (celHash2(gi) - 0.5) * 0.45;
    float stone = step(length(gf), 0.17 + 0.12 * celHash(gi + 3.0));
    float pick = celHash(gi + 11.0);
    float grit = fine * (1.0 - 0.7 * track) * (style == 2 ? 0.55 : 1.0);
    col *= 1.0 + grit * stone * (pick > 0.6 ? 0.28 : (pick < 0.3 ? -0.3 : 0.0));
    col *= 1.0 + (celNoise(p * 7.0) - 0.5) * (style == 2 ? 0.07 : 0.14) * fine;

    // Wear intensity: Barangay is heavily patched, Coastal weathered, Makati sleek.
    float wearScale = style == 2 ? 0.18 : (style == 1 ? 0.55 : 1.0);

    // Repaired patches: a rectangle per cell, darker (fresh) or paler (old),
    // ringed by a tar seam.
    float2 cs = float2(3.0, 8.0);
    float2 pc = floor(p / cs);
    float2 lp = p - pc * cs;
    float has = step(style == 2 ? 0.90 : 0.7, celHash(pc + 3.1));
    float2 half_ = float2(0.45 + 0.8 * celHash(pc + 9.0), 0.7 + 2.2 * celHash(pc + 4.0));
    float pd = boxDistance(lp, cs * 0.5 + (celHash2(pc) - 0.5) * float2(0.6, 1.6), half_);
    pd += (celNoise(lp * 4.0 + pc) - 0.5) * 0.06;
    float fresh = step(0.5, celHash(pc + 21.0));
    float3 patchCol = fresh > 0.5 ? asphaltTint * float3(0.58, 0.59, 0.65) : asphaltTint * float3(1.2, 1.17, 1.1);
    patchCol *= 0.95 + 0.1 * celNoise(lp * 5.0);
    col = lerp(col, patchCol, has * step(pd, 0.0) * wearScale);
    float seam = has * inkLine(abs(pd), 0.045, aa) * far * wearScale;
    col = lerp(col, asphaltTint * 0.32, seam * 0.85);
    gloss += seam * 0.6;

    // Utility trench: a long narrow strip of newer asphalt along the lane.
    if (style == 0) {
        float tc = floor(p.y / 40.0);
        float trench = step(0.62, celHash(float2(tc, 7.0)));
        float tx = (celHash(float2(tc, 8.0)) - 0.5) * 6.0;
        float ty = tc * 40.0 + 6.0 + 10.0 * celHash(float2(tc, 9.0));
        float td = boxDistance(p, float2(tx, ty + 9.0), float2(0.32, 9.0 + 6.0 * celHash(float2(tc, 10.0))));
        col = lerp(col, asphaltTint * float3(0.62, 0.63, 0.68) * (0.95 + 0.1 * celNoise(p * 6.0)), trench * step(td, 0.0));
        col = lerp(col, asphaltTint * 0.3, trench * inkLine(abs(td), 0.04, aa) * far * 0.85);
    }

    // Cracks: meandering contour cracks, some sealed with glossy tar snakes.
    float field = abs(celNoise(p * float2(1.1, 0.45) + 13.0) - 0.5);
    float crackZone = smoothstep(0.52, 0.62, celNoise(p * 0.22 + 3.0)) * wearScale;
    float sealed = step(0.55, celNoise(p * 0.12 + 40.0));
    float wobble = (celNoise(p * 9.0) - 0.5) * 0.012;
    float crack = inkLine(field + wobble, 0.012, aa * 0.25) * crackZone * (1.0 - sealed) * mid;
    float snake = inkLine(field + wobble * 0.5, 0.028, aa * 0.25) * crackZone * sealed * far;
    if (style != 2) {
        float yc = floor(p.y / 7.0);
        float ty0 = yc * 7.0 + 1.0 + 5.0 * celHash(float2(yc, 2.0));
        float across = abs(p.y - ty0 - (celNoise(float2(p.x * 1.3, yc)) - 0.5) * 0.5);
        float span = step(abs(p.x - (celHash(float2(yc, 5.0)) - 0.5) * 6.0), 0.8 + 2.0 * celHash(float2(yc, 6.0)));
        float lateral = step(0.45, celHash(float2(yc, 4.0))) * span * wearScale;
        float tarAcross = step(0.5, celHash(float2(yc, 3.0)));
        crack = max(crack, inkLine(across, 0.012, aa) * lateral * (1.0 - tarAcross) * mid);
        snake = max(snake, inkLine(across, 0.03, aa) * lateral * tarAcross * far);
        float gator = track * smoothstep(0.6, 0.7, celNoise(p * float2(0.6, 0.25) + 70.0)) * wearScale;
        if (gator * mid > 0.01) {
            float edge = cellEdges(p * float2(4.0, 3.0));
            crack = max(crack, inkLine(edge, 0.05, aa * 4.0) * gator * mid);
        }
    }
    col = lerp(col, asphaltTint * 0.22, crack * 0.9);
    col = lerp(col, float3(0.03, 0.03, 0.035), snake * 0.95);
    gloss += snake;

    // Kerbside: coastal drifted golden sand vs barangay dust/grime vs Makati clean edge.
    if (style == 1) {
        float sandDrift = smoothstep(halfWidth - 1.5, halfWidth - 0.1, ax) * smoothstep(0.28, 0.68, celNoise(p * float2(1.2, 0.35) + 19.0));
        col = lerp(col, float3(0.76, 0.65, 0.44), sandDrift * 0.72);
    } else if (style == 0) {
        float dust = smoothstep(3.0, 4.3, ax) * smoothstep(0.35, 0.65, celNoise(p * float2(1.5, 0.4) + 31.0));
        col = lerp(col, float3(0.36, 0.33, 0.27), dust * 0.4);
        float grime = smoothstep(3.6, 4.6, ax) * (0.55 + 0.45 * celNoise(p * float2(3.0, 0.5) + 2.0));
        col *= 1.0 - 0.38 * grime;
        col *= 1.0 - 0.2 * grime * roadDots(frag, grime * mid);
        float2 li = floor(p * 4.0);
        float litter = step(0.985, celHash(li + 50.0)) * smoothstep(2.8, 4.0, ax) * fine;
        float3 scrap = celHash(li + 51.0) > 0.5 ? float3(0.85, 0.82, 0.74) : float3(0.72, 0.18, 0.2);
        col = lerp(col, scrap, litter * step(length(frac(p * 4.0) - 0.5), 0.22));
    } else {
        float curbEdge = smoothstep(halfWidth - 0.75, halfWidth, ax);
        col *= 1.0 - 0.14 * curbEdge;
        gloss += 0.22;
    }

    // Potholes (Barangay & occasional Coastal, none on sleek Makati ave).
    if (style != 2) {
        float2 hs = float2(3.5, 11.0);
        float2 hc = floor(p / hs);
        float2 hl = p - hc * hs;
        float hole = step(style == 1 ? 0.90 : 0.8, celHash(hc + 61.0));
        float2 hcen = hs * 0.5 + (celHash2(hc + 62.0) - 0.5) * float2(2.0, 7.0);
        float hrad = 0.22 + 0.3 * celHash(hc + 63.0);
        float2 hv = hl - hcen;
        float hd = length(hv * float2(1.0, 0.8)) - hrad * (0.75 + 0.5 * celNoise(hl * 4.5 + hc));
        float inside = hole * step(hd, 0.0);
        float wall = smoothstep(-0.2, 0.9, hv.y / hrad);
        float3 cavity = lerp(asphaltTint * 0.18, asphaltTint * 0.62, wall);
        cavity *= 1.0 + 0.3 * stone * fine;
        col = lerp(col, cavity, inside);
        float lip = hole * step(0.0, hd) * (1.0 - smoothstep(0.04, 0.14, hd)) * step(0.4, celNoise(hl * 14.0));
        col = lerp(col, asphaltTint * 1.35, lip * mid);
        col = lerp(col, float3(0.03), hole * inkLine(abs(hd), 0.022, aa) * far);
    }

    // Oil drips (Barangay).
    if (style == 0) {
        float lane = 1.0 - smoothstep(0.15, 0.6, abs(ax - 2.6));
        float oilN = celNoise(p * float2(2.4, 0.8) + 9.0) + (celNoise(p * 6.0) - 0.5) * 0.12;
        float oilZone = lane * step(0.0, oilN - 0.7);
        float oilCore = lane * step(0.0, oilN - 0.78);
        col = lerp(col, col * float3(0.74, 0.72, 0.7), oilZone * 0.8);
        col = lerp(col, asphaltTint * float3(0.38, 0.36, 0.35), oilCore);
        gloss += oilZone * 0.7;
        float2 di = floor(p * float2(2.5, 1.2));
        float2 df = frac(p * float2(2.5, 1.2)) - 0.5;
        float drip = step(0.9, celHash(di + 77.0)) * lane * step(length(df * float2(1.0, 2.1)), 0.18 + 0.15 * celHash(di));
        col = lerp(col, asphaltTint * 0.45, drip * mid);
    }

    // Manhole covers & drain grates (Barangay & Makati).
    if (style != 1) {
        float mc = floor(p.y / 30.0);
        float hasCover = step(style == 2 ? 0.62 : 0.45, celHash(float2(mc, 81.0)));
        float2 mcen = float2((celHash(float2(mc, 82.0)) > 0.5 ? 1.0 : -1.0) * (1.0 + 1.8 * celHash(float2(mc, 83.0))),
                                          mc * 30.0 + 6.0 + 18.0 * celHash(float2(mc, 84.0)));
        float2 mv = p - mcen;
        float collar = boxDistance(p, mcen, float2(0.46));
        col = lerp(col, float3(0.3, 0.29, 0.27) * (0.9 + 0.2 * celNoise(p * 8.0)), hasCover * step(collar, 0.0));
        col = lerp(col, asphaltTint * 0.3, hasCover * inkLine(abs(collar), 0.025, aa) * far);
        float mr = length(mv);
        float lid = hasCover * step(mr, 0.33);
        float studs = step(0.55, frac(mv.x * 11.0)) * step(0.55, frac(mv.y * 11.0));
        float ringsOn = inkLine(abs(mr - 0.2), 0.015, aa) * fine;
        float3 iron = float3(0.17, 0.16, 0.155) * (1.0 + 0.55 * studs * fine) + float3(0.06, 0.025, 0.0) * smoothstep(0.55, 0.8, celNoise(mv * 9.0));
        iron = lerp(iron, float3(0.05), ringsOn);
        col = lerp(col, iron, lid);
        col = lerp(col, float3(0.02), hasCover * inkLine(abs(mr - 0.33), 0.022, aa) * far);
        gloss += lid * 0.8;

        float gc = floor(p.y / 18.0);
        float hasGrate = step(0.3, celHash(float2(gc, side * 91.0)));
        float2 gcen = float2(side * (halfWidth - 1.3), gc * 18.0 + 3.0 + 12.0 * celHash(float2(gc, side * 92.0)));
        float gd = boxDistance(p, gcen, float2(0.2, 0.48));
        float stain = hasGrate * (1.0 - smoothstep(0.0, 0.6, gd)) * (0.6 + 0.4 * celNoise(p * 6.0));
        col *= 1.0 - 0.35 * stain * (style == 2 ? 0.45 : 1.0);
        float2 gv = p - gcen;
        float slot = step(0.45, frac(gv.y * 9.0 + 0.5)) * step(boxDistance(p, gcen, float2(0.15, 0.43)), 0.0);
        float3 grate = lerp(float3(0.24, 0.23, 0.22), float3(0.015), slot * (0.3 + 0.7 * mid));
        col = lerp(col, grate, hasGrate * step(gd, 0.0));
        col = lerp(col, float3(0.02), hasGrate * inkLine(abs(gd), 0.02, aa) * far);
        gloss += hasGrate * step(gd, 0.0) * (1.0 - slot) * 0.6;
    }

    // Lane markings per location style.
    float wear = smoothstep(0.3, 0.75, celNoise(p * float2(4.0, 0.8) + 21.0)) * (1.0 - 0.6 * track);
    wear *= 1.0 - fine * step(0.72, celNoise(p * 18.0));
    if (style == 2) {
        // Makati / BGC: crisp double-yellow center divider, white dashed 4-lane markers, white edge lines.
        float crisp = lerp(0.86, 1.0, wear);
        float dblYellow = max(1.0 - smoothstep(0.065, 0.065 + aa, abs(ax - 0.14)), 0.0);
        float laneDash = step(frac(p.y / 8.0), 0.42) * (1.0 - smoothstep(0.075, 0.075 + aa, abs(ax - halfWidth * 0.50)));
        float edgeLine = 1.0 - smoothstep(0.08, 0.08 + aa, abs(ax - (halfWidth - 0.38)));
        col = lerp(col, float3(0.98, 0.82, 0.18), dblYellow * crisp * 0.96);
        col = lerp(col, float3(0.95, 0.96, 0.98), max(laneDash, edgeLine) * crisp * 0.92);
    } else if (style == 1) {
        // Coastal island highway: sun-faded yellow center dashes + soft white edge shoulder line.
        float dash = step(frac(p.y / 6.5), 0.48) * (1.0 - smoothstep(0.095, 0.095 + aa, ax));
        float edge = 1.0 - smoothstep(0.07, 0.07 + aa, abs(ax - (halfWidth - 0.55)));
        col = lerp(col, float3(0.92, 0.80, 0.42), dash * wear * 0.78);
        col = lerp(col, float3(0.86, 0.84, 0.78), edge * wear * 0.55);
    } else {
        // Barangay: classic worn center dashes + occasional zebra crossing.
        float dash = step(frac(p.y / 6.0), 0.5) * (1.0 - smoothstep(0.1, 0.1 + aa, abs(p.x)));
        float zc = floor(p.y / 120.0);
        float zebraOn = step(0.45, celHash(float2(zc, 101.0)));
        float zy = zc * 120.0 + 40.0 + 50.0 * celHash(float2(zc, 102.0));
        float zebra = zebraOn * step(abs(p.y - zy), 1.6) * step(0.5, frac(p.x / 1.1 + 0.25)) * step(ax, 4.0);
        float stopLine = zebraOn * step(abs(p.y - zy + 2.6), 0.18) * step(ax, 4.0) * step(p.x, 0.0);
        float zebraWear = smoothstep(0.2, 0.6, celNoise(p * float2(2.5, 3.0) + 55.0)) * (1.0 - 0.7 * track);
        col = lerp(col, float3(0.92, 0.84, 0.52), dash * wear * 0.9);
        col = lerp(col, float3(0.88, 0.88, 0.84), max(zebra, stopLine) * zebraWear * 0.85);
        col = lerp(col, asphaltTint * 0.22, crack * 0.9 * max(dash, zebra));
    }

    return float4(col, clamp(gloss, 0.0, 1.0));
}

[shader("fragment")]
float4 roadFragment(Varyings input) : SV_Target {
    float3 worldPosition = input.worldPosition;
    float2 texcoord = input.texcoord;
    float3 eyePosition = garnetEyePosition();
    float eyeDistance = length(worldPosition - eyePosition);
    int roadStyle = parameters.style;
    float roadHalfWidth = parameters.halfWidth > 0.5 ? parameters.halfWidth : 5.25;
    float nightGlow = clamp(garnetWind().w, 0.0, 1.0);
    float4 surface = roadAlbedo(texcoord, draw.tint.rgb, eyeDistance, input.position.xy, roadStyle, roadHalfWidth);
    float3 asphalt = surface.rgb;
    float3 n = normalize(input.worldNormal);
    float3 view = (eyePosition - worldPosition) / max(eyeDistance, 0.001);
    float3 light = garnetAmbient();
    float3 glint = float3(0.0);
    float sunBand = 0.0;
    for (int i = 0; i < garnetLightCount(); i++) {
        float3 direction;
        float3 radiance;
        garnetLight(i, worldPosition, direction, radiance);
        float lit = max(dot(n, direction), 0.0);
        if (i == 0) {
            lit *= garnetShadowVisibility(worldPosition);
            sunBand = lit > 0.3 ? 1.0 : 0.0;
            float spec = pow(max(dot(n, normalize(direction + view)), 0.0), 60.0);
            glint = radiance * step(0.45, spec) * sunBand * surface.a * 0.35;
            light += radiance * sunBand;
        } else if (i == 1) {
            light += radiance * (lit > 0.3 ? 1.0 : 0.0);
        } else {
            light += radiance * smoothstep(0.02, 0.55, lit);
        }
    }
    float3 rgb = asphalt * light + glint;
    if (nightGlow > 0.01) {
        float lampSpan = roadStyle == 2 ? 18.0 : 20.0;
        float lampMod = abs(texcoord.y - floor((texcoord.y + lampSpan * 0.5) / lampSpan) * lampSpan);
        float curbDist = abs(abs(texcoord.x) - (roadHalfWidth - 1.4));
        float pool = smoothstep(7.5, 0.0, length(float2(curbDist * 1.15, lampMod)));
        float3 lampCol = roadStyle == 2 ? float3(0.95, 0.84, 0.62) : float3(0.96, 0.76, 0.44);
        rgb += asphalt * lampCol * pool * nightGlow * (roadStyle == 2 ? 0.55 : 0.42);
        rgb += lampCol * surface.a * pool * nightGlow * (roadStyle == 2 ? 0.22 : 0.12);
    }
    float2 cellDots = input.position.xy / 5.0;
    float dots = step(length(frac(float2(cellDots.x - cellDots.y, cellDots.x + cellDots.y) * 0.7071) - 0.5), 0.3);
    rgb *= 1.0 - 0.25 * dots * (1.0 - sunBand) * (1.0 - 0.45 * nightGlow);
    return float4(garnetFog(rgb, worldPosition), 1.0);
}
