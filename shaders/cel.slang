// Cel-shading pieces shared by the toon, person, hair, road and sky programs.
//
// One ramp per material class (the Finish enum: 0 paint, 1 metal, 2 chrome,
// 3 cloth, 4 skin, 5 wood, 6 plaster, 7 glass, 8 plastic, 9 hair), as
// cel-shaded games author them:
//
// - bands: full light above lit 0.42, a mid tone (0.62) above 0.08, shade
//   below; each class sets how soft its terminators are (skin and plaster
//   blend a little, metal and hair snap);
// - shade tint: the shaded side shifts hue rather than only darkening, cool
//   and violet on paint, cloth and plaster, steel blue on metal, warm rose on
//   skin (light scattered under it) and warm brown on wood. The mid band
//   takes part of the shift.
//
// Plus the comic halftone screen and the value noise the surface details use.
module cel;

// Terminator half-width in lit units.
public float toonSoftness(int finish) {
    if (finish == 4) return 0.1;
    if (finish == 6 || finish == 3) return 0.035;
    if (finish == 5 || finish == 0 || finish == 8) return 0.02;
    return 0.004;
}

// The sun's band for a finish: 0 shade, 0.62 mid, 1 lit.
public float toonBand(int finish, float lit) {
    float s = toonSoftness(finish);
    return 0.62 * smoothstep(0.08 - s, 0.08 + s, lit) + 0.38 * smoothstep(0.42 - s, 0.42 + s, lit);
}

// Multiplier on the shaded colour (linear RGB), about luminance-neutral.
public float3 toonShadeTint(int finish) {
    if (finish == 4) return float3(1.16, 0.86, 0.86);
    if (finish == 5) return float3(1.08, 0.94, 0.86);
    if (finish == 9) return float3(1.04, 0.90, 1.10);
    if (finish == 1 || finish == 2) return float3(0.86, 0.96, 1.22);
    if (finish == 3) return float3(0.94, 0.88, 1.22);
    return float3(0.90, 0.92, 1.20);
}

// Applies the shade tint for a sun band.
public float3 toonShade(int finish, float band) {
    return lerp(toonShadeTint(finish), float3(1.0), band);
}

// A 45-degree dot screen of `scale`-pixel cells at pixel `frag`: 1 inside a
// dot, whose radius grows with `darkness`.
public float halftone(float2 frag, float darkness, float scale) {
    float2 cell = frag / scale;
    float2 rotated = float2(cell.x * 0.7071 - cell.y * 0.7071, cell.x * 0.7071 + cell.y * 0.7071);
    float d = length(frac(rotated) - 0.5);
    return step(d, darkness * 0.62);
}

// A pseudo-random value in 0..1 for a 2D lattice point.
public float celHash(float2 p) {
    return frac(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);
}

// Smooth value noise in 0..1.
public float celNoise(float2 p) {
    float2 i = floor(p);
    float2 f = frac(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    return lerp(lerp(celHash(i), celHash(i + float2(1.0, 0.0)), u.x),
                lerp(celHash(i + float2(0.0, 1.0)), celHash(i + float2(1.0, 1.0)), u.x), u.y);
}
