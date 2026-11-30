// Shared hair-card shading for the OpenGL and Metal wrappers (hair.glsl,
// hair.metal): alpha-tested strand strips in the toon look of person_core.glsl.
// Backend macros: SAMPLE_STRANDS, DDX, DDY, DISCARD, LIGHT_COUNT, LIGHT, SHADOW,
// FOG, AMBIENT, EYE_POSITION, FRONT_FACING, FRAG_COORD, RESULT. Inputs:
// worldPosition, worldNormal, texcoord, vertexColor, userParameters.
//
// Vertex colour: rgb = linear hair albedo (the toon code's alpha is ignored).
// Strand texture (linear RGBA8, root at v = 0): R = root-to-tip, G = strand
// brightness around 0.5, B = per-strand random, A = coverage.
// userParameters: w = strand texture height in texels.
float hairHalftone(vec2 frag, float darkness, float scale) {
  vec2 cell = frag / scale;
  vec2 rotated = vec2(cell.x * 0.7071 - cell.y * 0.7071, cell.x * 0.7071 + cell.y * 0.7071);
  float d = length(fract(rotated) - 0.5);
  return step(d, darkness * 0.62);
}

#define HAIR_BODY \
  vec4 strands = SAMPLE_STRANDS(texcoord); \
  vec3 dpdx = DDX(worldPosition); \
  vec3 dpdy = DDY(worldPosition); \
  vec2 dudx = DDX(texcoord); \
  vec2 dudy = DDY(texcoord); \
  /* Without mipmaps far cards would shimmer: as one pixel spans more texels, */ \
  /* lower the cut so the card reads as its average, fuller coverage. */ \
  float footprint = sqrt(max(dot(dudx, dudx), dot(dudy, dudy))) * userParameters.w; \
  float cut = mix(0.5, 0.2, smoothstep(1.5, 6.0, footprint)); \
  if (strands.a < cut) DISCARD; \
  vec3 n = normalize(worldNormal); \
  if (!FRONT_FACING) n = -n; \
  /* Strand tangent: the surface direction of increasing v (root to tip), from */ \
  /* the screen-space derivatives of position and uv. */ \
  float det = dudx.x * dudy.y - dudy.x * dudx.y; \
  vec3 strand = (dpdy * dudx.x - dpdx * dudy.x) * (det < 0.0 ? -1.0 : 1.0); \
  strand = strand - n * dot(strand, n); \
  strand = dot(strand, strand) > 1e-12 ? normalize(strand) : normalize(vec3(0.0, -1.0, 0.0) - n * -n.y + vec3(1e-4, 0.0, 0.0)); \
  vec3 albedo = vertexColor.rgb * (0.7 + 0.6 * strands.g); \
  albedo *= mix(0.55, 1.0, smoothstep(0.0, 0.35, strands.r)); \
  vec3 eye = normalize(EYE_POSITION - worldPosition); \
  vec3 shifted = normalize(strand + n * ((strands.b - 0.5) * 0.5 - 0.1)); \
  vec3 light = AMBIENT; \
  vec3 highlight = vec3(0.0); \
  float sunBand = 0.0; \
  for (int i = 0; i < LIGHT_COUNT; i++) { \
    vec3 direction; vec3 radiance; \
    LIGHT(i, worldPosition, direction, radiance); \
    float lit = max(dot(n, direction), 0.0); \
    if (i == 0) lit *= SHADOW(worldPosition); \
    float band = toonBand(9, lit); \
    if (i == 0) sunBand = band; \
    light += radiance * band; \
    vec3 h = normalize(direction + eye); \
    float th = dot(shifted, h); \
    float kk = pow(max(1.0 - th * th, 0.0), 90.0); \
    highlight += radiance * (albedo * 1.6 + 0.07) * smoothstep(0.5, 0.6, kk) * 0.8 * step(0.5, band); \
  } \
  vec3 rgb = albedo * light * toonShade(9, sunBand) + highlight * 0.55; \
  float rim = pow(1.0 - abs(dot(n, eye)), 3.0); \
  rgb += vec3(1.0, 0.78, 0.45) * step(0.45, rim) * 0.18 * sunBand; \
  float shade = 1.0 - sunBand; \
  float dots = hairHalftone(FRAG_COORD, shade * 0.55, 5.0); \
  rgb *= 1.0 - 0.28 * dots * shade; \
  RESULT(vec4(FOG(rgb, worldPosition), 1.0));
