// Shared character shading for the OpenGL and Metal wrappers (person.glsl,
// person.metal): the toon look of toon_core.glsl plus a per-model detail atlas.
// Backend macros: SAMPLE_DETAIL, DDX, DDY, LIGHT_COUNT, LIGHT, SHADOW, FOG,
// AMBIENT, EYE_POSITION, FRONT_FACING, FRAG_COORD, RESULT. Inputs: worldPosition,
// worldNormal, texcoord, vertexColor, userParameters.
//
// Vertex colour: rgb = linear albedo, a = (finish * 5 + wear) / 64 as in toon.
// Atlas (linear RGBA8): R = height, 0.5 + h / 6 mm; G = ambient occlusion;
// B = redness (~0.3 blush, 1 lips); A = painted ink.
// userParameters: x = bump scale, w = atlas width in texels.
float personHalftone(vec2 frag, float darkness, float scale) {
  vec2 cell = frag / scale;
  vec2 rotated = vec2(cell.x * 0.7071 - cell.y * 0.7071, cell.x * 0.7071 + cell.y * 0.7071);
  float d = length(fract(rotated) - 0.5);
  return step(d, darkness * 0.62);
}

#define PERSON_BODY \
  int code = int(vertexColor.a * 64.0); \
  int finish = code / 5; \
  vec3 albedo = vertexColor.rgb; \
  bool skin = finish == 4; \
  bool hair = finish == 9; \
  vec4 detail = SAMPLE_DETAIL(texcoord); \
  /* Bump from the height channel (Mikkelsen 2010, surface gradient from screen derivatives). */ \
  /* Fades out where one pixel covers more than ~2 texels: without mipmaps the derivatives turn to noise. */ \
  vec3 dpdx = DDX(worldPosition); \
  vec3 dpdy = DDY(worldPosition); \
  vec2 dudx = DDX(texcoord); \
  vec2 dudy = DDY(texcoord); \
  float footprint = sqrt(max(dot(dudx, dudx), dot(dudy, dudy))) * userParameters.w; \
  float near = 1.0 - smoothstep(1.0, 2.5, footprint); \
  float height = (detail.r - 0.5) * 0.006 * userParameters.x * near; \
  float hx = DDX(height); \
  float hy = DDY(height); \
  vec3 n = normalize(worldNormal); \
  if (!FRONT_FACING) n = -n; \
  vec3 r1 = cross(dpdy, n); \
  vec3 r2 = cross(n, dpdx); \
  float det = dot(dpdx, r1); \
  vec3 surfaceGradient = (det < 0.0 ? -1.0 : 1.0) * (hx * r1 + hy * r2); \
  n = normalize(abs(det) * n - surfaceGradient); \
  /* Ambient occlusion, redness and ink. */ \
  float ao = mix(1.0, detail.g, 0.35 + 0.65 * near); \
  if (skin) { \
    float red = detail.b; \
    vec3 tone = mix(vec3(1.0, 0.80, 0.78), vec3(0.92, 0.62, 0.60), smoothstep(0.35, 0.95, red)); \
    albedo *= mix(vec3(1.0), tone, clamp(red * 1.6, 0.0, 1.0)); \
  } \
  albedo *= 0.82 + 0.18 * ao; \
  albedo = mix(albedo, vec3(0.020, 0.012, 0.010), detail.a); \
  vec3 eye = normalize(EYE_POSITION - worldPosition); \
  /* Hair strands run down the head: world up projected onto the surface, nudged by the */ \
  /* height channel so the highlight band breaks along strands. */ \
  vec3 strand = vec3(0.0, 1.0, 0.0) - n * n.y; \
  strand = strand + (1.0 - min(dot(strand, strand) * 25.0, 1.0)) * cross(n, vec3(1.0, 0.0, 0.0)); \
  strand = normalize(strand + n * (detail.r - 0.5) * 1.2); \
  /* Skin warms the sky's ambient a little (light scattered under the skin), */ \
  /* so fair skin in shade reads warm rather than grey. */ \
  vec3 light = AMBIENT * ao * (skin ? vec3(1.08, 0.97, 0.9) : vec3(1.0)); \
  vec3 highlight = vec3(0.0); \
  float sunBand = 0.0; \
  for (int i = 0; i < LIGHT_COUNT; i++) { \
    vec3 direction; vec3 radiance; \
    LIGHT(i, worldPosition, direction, radiance); \
    float lit = max(dot(n, direction), 0.0); \
    /* Skin takes cast shadow only lightly: a character's own shadow map on */ \
    /* a curved face breaks into blotches (acne), as toon games avoid.     */ \
    if (i == 0) lit *= skin ? mix(1.0, SHADOW(worldPosition), 0.3) : SHADOW(worldPosition); \
    float band = toonBand(finish, lit); \
    if (i == 0) sunBand = band; \
    float direct = band * (0.85 + 0.15 * ao); \
    light += radiance * direct; \
    vec3 h = normalize(direction + eye); \
    float nh = max(dot(n, h), 0.0); \
    if (skin) { \
      /* Light bleeding through at the terminator, and a faint broad sheen; lips glint. */ \
      float terminator = smoothstep(0.0, 0.1, lit) * (1.0 - smoothstep(0.1, 0.34, lit)); \
      light += radiance * vec3(0.55, 0.16, 0.08) * terminator * 0.55; \
      float lips = smoothstep(0.7, 0.95, detail.b); \
      highlight += radiance * (pow(nh, 12.0) * 0.07 + step(0.6, pow(nh, 48.0)) * lips * 0.5) * step(0.5, band); \
    } else if (hair) { \
      float th = dot(strand, h); \
      float kk = pow(max(1.0 - th * th, 0.0), 90.0); \
      highlight += radiance * (albedo * 1.6 + 0.07) * smoothstep(0.5, 0.6, kk) * 0.8 * step(0.5, band); \
    } else { \
      float spec = pow(nh, 60.0); \
      float shine = finish == 8 ? 0.35 : (finish == 2 ? 1.0 : (finish == 1 ? 0.8 : 0.0)); \
      highlight += radiance * step(0.55, spec) * shine * (i == 0 ? step(0.5, band) : 1.0); \
    } \
  } \
  vec3 rgb = albedo * light * toonShade(finish, sunBand) + highlight * 0.55; \
  float rim = pow(1.0 - max(dot(n, eye), 0.0), 3.0); \
  rgb += vec3(1.0, 0.78, 0.45) * step(0.45, rim) * 0.18 * (skin ? 1.4 : 1.0) * sunBand; \
  float shade = 1.0 - sunBand; \
  float dots = personHalftone(FRAG_COORD, shade * 0.55, 5.0); \
  rgb *= 1.0 - 0.28 * dots * shade; \
  RESULT(vec4(FOG(rgb, worldPosition), 1.0));
