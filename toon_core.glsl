// Shared cel-shading body for the OpenGL and Metal wrappers (toon.glsl,
// toon.metal). Backend macros: SAMPLE_MARKS, LIGHT_COUNT, LIGHT, SHADOW, FOG,
// AMBIENT, EYE_POSITION, FRONT_FACING, FRAG_COORD, RESULT. Inputs: worldPosition,
// worldNormal, texcoord, vertexColor, tint, userParameters.
float halftone(vec2 frag, float darkness, float scale) {
  vec2 cell = frag / scale;
  vec2 rotated = vec2(cell.x * 0.7071 - cell.y * 0.7071, cell.x * 0.7071 + cell.y * 0.7071);
  float d = length(fract(rotated) - 0.5);
  return step(d, darkness * 0.62);
}

float detailHash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float detailNoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(detailHash(i), detailHash(i + vec2(1.0, 0.0)), u.x),
             mix(detailHash(i + vec2(0.0, 1.0)), detailHash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// World-space surface detail for each finish, as a multiplier on albedo.
// `plane` is the surface's own 2D coordinates (planar projection on its
// dominant axis), `up` is how vertical the surface is (1 = wall), `fine`
// fades high-frequency detail out with distance so it never shimmers.
vec3 surfaceDetail(int finish, vec2 plane, vec3 world, float wall, float fine, float wear) {
  float m = 1.0;
  vec3 tintShift = vec3(1.0);
  if (finish == 6) {
    // Plaster: stipple, patched blotches and hairline cracks.
    m *= 1.0 + (detailNoise(plane * 22.0) - 0.5) * 0.14 * fine;
    m *= 1.0 + (detailNoise(plane * 0.7 + 4.0) - 0.5) * 0.22;
    float patchArea = step(0.68, detailNoise(floor(plane * 1.6) + 11.0));
    m *= 1.0 - 0.07 * patchArea;
    float crack = smoothstep(0.018, 0.0, abs(detailNoise(plane * 1.4 + 7.0) - 0.5)) * step(0.55, detailNoise(plane * 0.35 + 2.0));
    m *= 1.0 - 0.38 * crack * fine;
  } else if (finish == 0) {
    // Paint: brush streaks and faded patches.
    m *= 1.0 + (detailNoise(vec2(plane.x * 2.0, plane.y * 18.0)) - 0.5) * 0.1 * fine;
    tintShift = mix(vec3(1.0), vec3(1.06, 1.04, 0.98), smoothstep(0.55, 0.8, detailNoise(plane * 0.9 + 3.0)));
  } else if (finish == 5) {
    // Wood: grain lines and plank seams.
    float grain = sin((plane.y + detailNoise(plane * vec2(0.8, 4.0)) * 0.6) * 55.0);
    m *= 1.0 + grain * 0.07 * fine;
    float seam = smoothstep(0.03, 0.0, abs(fract(plane.x * 3.5) - 0.5) - 0.47);
    m *= 1.0 - 0.3 * seam * fine;
  } else if (finish == 1) {
    // Corrugated and sheet metal: ridges catch the light in bands.
    m *= 1.0 + sin(plane.x * 26.0) * 0.09 * fine;
    m *= 1.0 + (detailNoise(plane * 3.0) - 0.5) * 0.12;
  } else if (finish == 3) {
    // Cloth: a fine weave and soft folds.
    m *= 1.0 + sin(plane.x * 140.0) * sin(plane.y * 140.0) * 0.06 * fine;
    m *= 1.0 + (detailNoise(plane * 2.5) - 0.5) * 0.12;
  } else if (finish == 7) {
    // Glass: dirty, streaky panes.
    m *= 1.0 + (detailNoise(vec2(plane.x * 6.0, plane.y * 0.8)) - 0.5) * 0.3;
  } else if (finish == 8) {
    // Plastic: scuffs.
    m *= 1.0 - 0.1 * smoothstep(0.7, 0.9, detailNoise(plane * 9.0)) * fine;
  }
  if (finish != 4 && finish != 10) {
    // Water stains run down walls; grime and splashback gather near the ground.
    float streak = smoothstep(0.45, 0.85, detailNoise(vec2(plane.x * 2.6, world.y * 0.22)));
    m *= 1.0 - 0.16 * streak * wall * (0.5 + wear);
    m *= 1.0 - 0.22 * wall * smoothstep(0.7, 0.0, world.y);
  }
  return tintShift * m;
}

#define TOON_BODY \
  float wear = userParameters.x; \
  int finish = int(userParameters.y + 0.5); \
  vec3 albedo = tint.rgb; \
  if (userParameters.z > 0.5) { \
    int code = int(vertexColor.a * 64.0); \
    finish = code / 5; \
    wear = float(code - finish * 5) / 4.0; \
    albedo = vertexColor.rgb; \
  } \
  vec4 marks = SAMPLE_MARKS(texcoord); \
  float bare = 0.0; \
  float rust = 0.0; \
  float grime = marks.b * wear; \
  if (finish == 0 || finish == 5 || finish == 8) { \
    float chip = smoothstep(0.86 - 0.2 * wear, 0.88 - 0.2 * wear, marks.r) * step(0.01, wear); \
    vec3 under = finish == 5 ? albedo * 0.55 : (finish == 8 ? albedo * 1.25 : vec3(0.58, 0.60, 0.58)); \
    albedo = mix(albedo, under, chip); \
    bare = finish == 0 ? chip : 0.0; \
    rust = finish == 0 ? smoothstep(0.62, 0.78, marks.g) * wear * (0.4 + chip) : 0.0; \
  } else if (finish == 1) { \
    rust = smoothstep(0.55, 0.75, marks.g) * wear; \
    bare = 1.0; \
  } else if (finish == 6) { \
    float flake = smoothstep(0.84 - 0.18 * wear, 0.86 - 0.18 * wear, marks.r); \
    albedo = mix(albedo, albedo * vec3(0.78, 0.76, 0.72), flake); \
  } else if (finish == 2) { \
    albedo = mix(albedo, albedo * vec3(1.05, 1.0, 0.85), marks.g * 0.5); \
  } \
  float nightGlow = clamp(NIGHT_GLOW, 0.0, 1.0); \
  float glowFactor = 0.0; \
  if (finish == 10) { \
    if (wear <= 0.1) { \
      glowFactor = 1.0; \
    } else if (wear <= 0.35) { \
      glowFactor = smoothstep(0.05, 0.55, nightGlow); \
    } else { \
      glowFactor = smoothstep(0.15 + wear * 0.25, 0.72, nightGlow); \
    } \
  } \
  if (finish != 10) { \
    albedo = mix(albedo, vec3(0.48, 0.20, 0.08), clamp(rust, 0.0, 1.0) * 0.85); \
    albedo *= 1.0 - 0.3 * clamp(grime, 0.0, 1.0); \
    if (finish != 4 && finish != 7) { \
      float scratch = smoothstep(0.86, 0.9, marks.a) * wear; \
      albedo = mix(albedo, albedo * 0.55, scratch); \
    } \
  } \
  vec3 n = normalize(worldNormal); \
  if (!FRONT_FACING) n = -n; \
  vec3 eye = normalize(EYE_POSITION - worldPosition); \
  if (finish != 10) { \
    vec3 an = abs(n); \
    vec2 plane = an.y > 0.7 ? worldPosition.xz : (an.x > an.z ? worldPosition.zy : worldPosition.xy); \
    float fine = smoothstep(28.0, 6.0, length(EYE_POSITION - worldPosition)); \
    albedo *= surfaceDetail(finish, plane, worldPosition, smoothstep(0.6, 0.2, an.y), fine, wear); \
  } \
  vec3 light = AMBIENT; \
  vec3 highlight = vec3(0.0); \
  float sunBand = 0.0; \
  int shadeFinish = finish == 10 ? 7 : finish; \
  for (int i = 0; i < LIGHT_COUNT; i++) { \
    vec3 direction; vec3 radiance; \
    LIGHT(i, worldPosition, direction, radiance); \
    float lit = max(dot(n, direction), 0.0); \
    if (i == 0) lit *= SHADOW(worldPosition); \
    float band = toonBand(shadeFinish, lit); \
    if (i == 0) sunBand = band; \
    light += radiance * band; \
    vec3 h = normalize(direction + eye); \
    float spec = pow(max(dot(n, h), 0.0), shadeFinish == 2 ? 24.0 : 60.0); \
    float shine = shadeFinish == 2 ? 1.0 : (shadeFinish == 7 ? 0.9 : bare * (1.0 - rust) * 0.8 + (shadeFinish == 8 ? 0.35 : 0.0)); \
    highlight += radiance * step(0.55, spec) * shine * (i == 0 ? step(0.5, band) : 1.0); \
  } \
  vec3 rgb = albedo * light * toonShade(shadeFinish, sunBand) + highlight * 0.55; \
  if (finish == 2) { \
    float band = smoothstep(-0.05, 0.05, reflect(-eye, n).y); \
    rgb = mix(albedo * vec3(0.32, 0.30, 0.34), albedo * vec3(1.25, 1.2, 1.1), band) * (0.6 + 0.4 * sunBand) + highlight; \
  } \
  float rim = pow(1.0 - max(dot(n, eye), 0.0), 3.0); \
  rgb += vec3(1.0, 0.78, 0.45) * step(0.45, rim) * 0.18 * (finish == 4 ? 1.4 : 1.0) * sunBand; \
  float shade = 1.0 - sunBand; \
  float dots = halftone(FRAG_COORD, shade * (0.55 + 0.6 * clamp(grime, 0.0, 1.0)), 5.0); \
  rgb *= 1.0 - 0.28 * dots * shade * (1.0 - glowFactor); \
  if (glowFactor > 0.001) { \
    rgb = mix(rgb, albedo * (0.55 + 1.15 * glowFactor) + vec3(0.08, 0.07, 0.04) * glowFactor, glowFactor); \
  } \
  RESULT(vec4(FOG(rgb, worldPosition), 1.0));
