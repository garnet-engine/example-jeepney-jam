// Shared road-surface body for the OpenGL and Metal wrappers.
// texcoord is (lateral metres from the centreline, distance along the road).
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
vec2 hash2(vec2 p) { return vec2(hash(p), hash(p + vec2(17.3, 41.9))); }
float noise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
// Signed distance to a box centred at c with half extents b.
float boxDistance(vec2 p, vec2 c, vec2 b) {
  vec2 d = abs(p - c) - b;
  return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0);
}
// 1 within `w` of zero, softened by the pixel footprint `aa` and faded once
// the line is thinner than a pixel, so far lines dissolve instead of crawling.
float inkLine(float x, float w, float aa) {
  return (1.0 - smoothstep(w - aa, w + aa, x)) * min(1.0, w / aa);
}
// Rotated screen dots for comic shading; `amount` 0..1 grows them.
float roadDots(vec2 frag, float amount) {
  vec2 cell = frag / 5.0;
  vec2 r = vec2(cell.x - cell.y, cell.x + cell.y) * 0.7071;
  return step(length(fract(r) - 0.5), 0.6 * sqrt(clamp(amount, 0.0, 1.0)));
}
// Distance to the edges of a cell pattern, for alligator cracking.
float cellEdges(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  float first = 8.0, second = 8.0;
  for (int y = -1; y <= 1; y++) {
    for (int x = -1; x <= 1; x++) {
      vec2 o = vec2(float(x), float(y));
      vec2 q = o + 0.15 + 0.7 * hash2(i + o) - f;
      float d = dot(q, q);
      if (d < first) { second = first; first = d; } else if (d < second) { second = d; }
    }
  }
  return sqrt(second) - sqrt(first);
}

// Albedo of the asphalt at p (rgb) and how glossy it is (a). `d` is the
// distance from the eye, `frag` the pixel for halftone grime.
// `style`: 0 = Barangay, 1 = Coastal, 2 = Makati.
vec4 roadAlbedo(vec2 p, vec3 base, float d, vec2 frag, int style, float halfWidth) {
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
  float blot = noise(p * vec2(0.3, 0.18)) * 0.6 + noise(p * 0.9 + 5.0) * 0.4;
  float tone = mix(blot, floor(blot * 4.0) / 4.0, 0.7);
  float toneAmp = style == 2 ? 0.14 : 0.26;
  vec3 col = base * ((1.0 - toneAmp * 0.5) + toneAmp * tone);

  // Wheel tracks: polished darker bands where the tyres run.
  float t1 = style == 2 ? 1.85 : 1.85;
  float t2 = style == 2 ? 5.25 : 3.35;
  float track = max(1.0 - smoothstep(0.18, 0.45, abs(ax - t1)), 1.0 - smoothstep(0.18, 0.45, abs(ax - t2)));
  track *= 0.65 + 0.35 * noise(vec2(p.x * 2.0, p.y * 0.12));
  col = mix(col, base * vec3(0.74, 0.74, 0.78), track * (style == 2 ? 0.38 : 0.6));
  gloss += track * (style == 2 ? 0.50 : 0.35);

  // Aggregate: pale and dark stones, rubbed smooth in the tracks.
  vec2 gp = p * 13.0;
  vec2 gi = floor(gp);
  vec2 gf = fract(gp) - 0.5 - (hash2(gi) - 0.5) * 0.45;
  float stone = step(length(gf), 0.17 + 0.12 * hash(gi + 3.0));
  float pick = hash(gi + 11.0);
  float grit = fine * (1.0 - 0.7 * track) * (style == 2 ? 0.55 : 1.0);
  col *= 1.0 + grit * stone * (pick > 0.6 ? 0.28 : (pick < 0.3 ? -0.3 : 0.0));
  col *= 1.0 + (noise(p * 7.0) - 0.5) * (style == 2 ? 0.07 : 0.14) * fine;

  // Wear intensity: Barangay is heavily patched, Coastal weathered, Makati sleek.
  float wearScale = style == 2 ? 0.18 : (style == 1 ? 0.55 : 1.0);

  // Repaired patches: a rectangle per cell, darker (fresh) or paler (old),
  // ringed by a tar seam.
  vec2 cs = vec2(3.0, 8.0);
  vec2 pc = floor(p / cs);
  vec2 lp = p - pc * cs;
  float has = step(style == 2 ? 0.90 : 0.7, hash(pc + 3.1));
  vec2 half_ = vec2(0.45 + 0.8 * hash(pc + 9.0), 0.7 + 2.2 * hash(pc + 4.0));
  float pd = boxDistance(lp, cs * 0.5 + (hash2(pc) - 0.5) * vec2(0.6, 1.6), half_);
  pd += (noise(lp * 4.0 + pc) - 0.5) * 0.06;
  float fresh = step(0.5, hash(pc + 21.0));
  vec3 patchCol = fresh > 0.5 ? base * vec3(0.58, 0.59, 0.65) : base * vec3(1.2, 1.17, 1.1);
  patchCol *= 0.95 + 0.1 * noise(lp * 5.0);
  col = mix(col, patchCol, has * step(pd, 0.0) * wearScale);
  float seam = has * inkLine(abs(pd), 0.045, aa) * far * wearScale;
  col = mix(col, base * 0.32, seam * 0.85);
  gloss += seam * 0.6;

  // Utility trench: a long narrow strip of newer asphalt along the lane.
  if (style == 0) {
    float tc = floor(p.y / 40.0);
    float trench = step(0.62, hash(vec2(tc, 7.0)));
    float tx = (hash(vec2(tc, 8.0)) - 0.5) * 6.0;
    float ty = tc * 40.0 + 6.0 + 10.0 * hash(vec2(tc, 9.0));
    float td = boxDistance(p, vec2(tx, ty + 9.0), vec2(0.32, 9.0 + 6.0 * hash(vec2(tc, 10.0))));
    col = mix(col, base * vec3(0.62, 0.63, 0.68) * (0.95 + 0.1 * noise(p * 6.0)), trench * step(td, 0.0));
    col = mix(col, base * 0.3, trench * inkLine(abs(td), 0.04, aa) * far * 0.85);
  }

  // Cracks: meandering contour cracks, some sealed with glossy tar snakes.
  float field = abs(noise(p * vec2(1.1, 0.45) + 13.0) - 0.5);
  float crackZone = smoothstep(0.52, 0.62, noise(p * 0.22 + 3.0)) * wearScale;
  float sealed = step(0.55, noise(p * 0.12 + 40.0));
  float wobble = (noise(p * 9.0) - 0.5) * 0.012;
  float crack = inkLine(field + wobble, 0.012, aa * 0.25) * crackZone * (1.0 - sealed) * mid;
  float snake = inkLine(field + wobble * 0.5, 0.028, aa * 0.25) * crackZone * sealed * far;
  if (style != 2) {
    float yc = floor(p.y / 7.0);
    float ty0 = yc * 7.0 + 1.0 + 5.0 * hash(vec2(yc, 2.0));
    float across = abs(p.y - ty0 - (noise(vec2(p.x * 1.3, yc)) - 0.5) * 0.5);
    float span = step(abs(p.x - (hash(vec2(yc, 5.0)) - 0.5) * 6.0), 0.8 + 2.0 * hash(vec2(yc, 6.0)));
    float lateral = step(0.45, hash(vec2(yc, 4.0))) * span * wearScale;
    float tarAcross = step(0.5, hash(vec2(yc, 3.0)));
    crack = max(crack, inkLine(across, 0.012, aa) * lateral * (1.0 - tarAcross) * mid);
    snake = max(snake, inkLine(across, 0.03, aa) * lateral * tarAcross * far);
    float gator = track * smoothstep(0.6, 0.7, noise(p * vec2(0.6, 0.25) + 70.0)) * wearScale;
    if (gator * mid > 0.01) {
      float edge = cellEdges(p * vec2(4.0, 3.0));
      crack = max(crack, inkLine(edge, 0.05, aa * 4.0) * gator * mid);
    }
  }
  col = mix(col, base * 0.22, crack * 0.9);
  col = mix(col, vec3(0.03, 0.03, 0.035), snake * 0.95);
  gloss += snake;

  // Kerbside: coastal drifted golden sand vs barangay dust/grime vs Makati clean edge.
  if (style == 1) {
    float sandDrift = smoothstep(halfWidth - 1.5, halfWidth - 0.1, ax) * smoothstep(0.28, 0.68, noise(p * vec2(1.2, 0.35) + 19.0));
    col = mix(col, vec3(0.76, 0.65, 0.44), sandDrift * 0.72);
  } else if (style == 0) {
    float dust = smoothstep(3.0, 4.3, ax) * smoothstep(0.35, 0.65, noise(p * vec2(1.5, 0.4) + 31.0));
    col = mix(col, vec3(0.36, 0.33, 0.27), dust * 0.4);
    float grime = smoothstep(3.6, 4.6, ax) * (0.55 + 0.45 * noise(p * vec2(3.0, 0.5) + 2.0));
    col *= 1.0 - 0.38 * grime;
    col *= 1.0 - 0.2 * grime * roadDots(frag, grime * mid);
    vec2 li = floor(p * 4.0);
    float litter = step(0.985, hash(li + 50.0)) * smoothstep(2.8, 4.0, ax) * fine;
    vec3 scrap = hash(li + 51.0) > 0.5 ? vec3(0.85, 0.82, 0.74) : vec3(0.72, 0.18, 0.2);
    col = mix(col, scrap, litter * step(length(fract(p * 4.0) - 0.5), 0.22));
  } else {
    float curbEdge = smoothstep(halfWidth - 0.75, halfWidth, ax);
    col *= 1.0 - 0.14 * curbEdge;
    gloss += 0.22;
  }

  // Potholes (Barangay & occasional Coastal, none on sleek Makati ave).
  if (style != 2) {
    vec2 hs = vec2(3.5, 11.0);
    vec2 hc = floor(p / hs);
    vec2 hl = p - hc * hs;
    float hole = step(style == 1 ? 0.90 : 0.8, hash(hc + 61.0));
    vec2 hcen = hs * 0.5 + (hash2(hc + 62.0) - 0.5) * vec2(2.0, 7.0);
    float hrad = 0.22 + 0.3 * hash(hc + 63.0);
    vec2 hv = hl - hcen;
    float hd = length(hv * vec2(1.0, 0.8)) - hrad * (0.75 + 0.5 * noise(hl * 4.5 + hc));
    float inside = hole * step(hd, 0.0);
    float wall = smoothstep(-0.2, 0.9, hv.y / hrad);
    vec3 cavity = mix(base * 0.18, base * 0.62, wall);
    cavity *= 1.0 + 0.3 * stone * fine;
    col = mix(col, cavity, inside);
    float lip = hole * step(0.0, hd) * (1.0 - smoothstep(0.04, 0.14, hd)) * step(0.4, noise(hl * 14.0));
    col = mix(col, base * 1.35, lip * mid);
    col = mix(col, vec3(0.03), hole * inkLine(abs(hd), 0.022, aa) * far);
  }

  // Oil drips (Barangay).
  if (style == 0) {
    float lane = 1.0 - smoothstep(0.15, 0.6, abs(ax - 2.6));
    float oilN = noise(p * vec2(2.4, 0.8) + 9.0) + (noise(p * 6.0) - 0.5) * 0.12;
    float oilZone = lane * step(0.0, oilN - 0.7);
    float oilCore = lane * step(0.0, oilN - 0.78);
    col = mix(col, col * vec3(0.74, 0.72, 0.7), oilZone * 0.8);
    col = mix(col, base * vec3(0.38, 0.36, 0.35), oilCore);
    gloss += oilZone * 0.7;
    vec2 di = floor(p * vec2(2.5, 1.2));
    vec2 df = fract(p * vec2(2.5, 1.2)) - 0.5;
    float drip = step(0.9, hash(di + 77.0)) * lane * step(length(df * vec2(1.0, 2.1)), 0.18 + 0.15 * hash(di));
    col = mix(col, base * 0.45, drip * mid);
  }

  // Manhole covers & drain grates (Barangay & Makati).
  if (style != 1) {
    float mc = floor(p.y / 30.0);
    float hasCover = step(style == 2 ? 0.62 : 0.45, hash(vec2(mc, 81.0)));
    vec2 mcen = vec2((hash(vec2(mc, 82.0)) > 0.5 ? 1.0 : -1.0) * (1.0 + 1.8 * hash(vec2(mc, 83.0))),
                     mc * 30.0 + 6.0 + 18.0 * hash(vec2(mc, 84.0)));
    vec2 mv = p - mcen;
    float collar = boxDistance(p, mcen, vec2(0.46));
    col = mix(col, vec3(0.3, 0.29, 0.27) * (0.9 + 0.2 * noise(p * 8.0)), hasCover * step(collar, 0.0));
    col = mix(col, base * 0.3, hasCover * inkLine(abs(collar), 0.025, aa) * far);
    float mr = length(mv);
    float lid = hasCover * step(mr, 0.33);
    float studs = step(0.55, fract(mv.x * 11.0)) * step(0.55, fract(mv.y * 11.0));
    float ringsOn = inkLine(abs(mr - 0.2), 0.015, aa) * fine;
    vec3 iron = vec3(0.17, 0.16, 0.155) * (1.0 + 0.55 * studs * fine) + vec3(0.06, 0.025, 0.0) * smoothstep(0.55, 0.8, noise(mv * 9.0));
    iron = mix(iron, vec3(0.05), ringsOn);
    col = mix(col, iron, lid);
    col = mix(col, vec3(0.02), hasCover * inkLine(abs(mr - 0.33), 0.022, aa) * far);
    gloss += lid * 0.8;

    float gc = floor(p.y / 18.0);
    float hasGrate = step(0.3, hash(vec2(gc, side * 91.0)));
    vec2 gcen = vec2(side * (halfWidth - 1.3), gc * 18.0 + 3.0 + 12.0 * hash(vec2(gc, side * 92.0)));
    float gd = boxDistance(p, gcen, vec2(0.2, 0.48));
    float stain = hasGrate * (1.0 - smoothstep(0.0, 0.6, gd)) * (0.6 + 0.4 * noise(p * 6.0));
    col *= 1.0 - 0.35 * stain * (style == 2 ? 0.45 : 1.0);
    vec2 gv = p - gcen;
    float slot = step(0.45, fract(gv.y * 9.0 + 0.5)) * step(boxDistance(p, gcen, vec2(0.15, 0.43)), 0.0);
    vec3 grate = mix(vec3(0.24, 0.23, 0.22), vec3(0.015), slot * (0.3 + 0.7 * mid));
    col = mix(col, grate, hasGrate * step(gd, 0.0));
    col = mix(col, vec3(0.02), hasGrate * inkLine(abs(gd), 0.02, aa) * far);
    gloss += hasGrate * step(gd, 0.0) * (1.0 - slot) * 0.6;
  }

  // Lane markings per location style.
  float wear = smoothstep(0.3, 0.75, noise(p * vec2(4.0, 0.8) + 21.0)) * (1.0 - 0.6 * track);
  wear *= 1.0 - fine * step(0.72, noise(p * 18.0));
  if (style == 2) {
    // Makati / BGC: crisp double-yellow center divider, white dashed 4-lane markers, white edge lines.
    float crisp = mix(0.86, 1.0, wear);
    float dblYellow = max(1.0 - smoothstep(0.065, 0.065 + aa, abs(ax - 0.14)), 0.0);
    float laneDash = step(fract(p.y / 8.0), 0.42) * (1.0 - smoothstep(0.075, 0.075 + aa, abs(ax - halfWidth * 0.50)));
    float edgeLine = 1.0 - smoothstep(0.08, 0.08 + aa, abs(ax - (halfWidth - 0.38)));
    col = mix(col, vec3(0.98, 0.82, 0.18), dblYellow * crisp * 0.96);
    col = mix(col, vec3(0.95, 0.96, 0.98), max(laneDash, edgeLine) * crisp * 0.92);
  } else if (style == 1) {
    // Coastal island highway: sun-faded yellow center dashes + soft white edge shoulder line.
    float dash = step(fract(p.y / 6.5), 0.48) * (1.0 - smoothstep(0.095, 0.095 + aa, ax));
    float edge = 1.0 - smoothstep(0.07, 0.07 + aa, abs(ax - (halfWidth - 0.55)));
    col = mix(col, vec3(0.92, 0.80, 0.42), dash * wear * 0.78);
    col = mix(col, vec3(0.86, 0.84, 0.78), edge * wear * 0.55);
  } else {
    // Barangay: classic worn center dashes + occasional zebra crossing.
    float dash = step(fract(p.y / 6.0), 0.5) * (1.0 - smoothstep(0.1, 0.1 + aa, abs(p.x)));
    float zc = floor(p.y / 120.0);
    float zebraOn = step(0.45, hash(vec2(zc, 101.0)));
    float zy = zc * 120.0 + 40.0 + 50.0 * hash(vec2(zc, 102.0));
    float zebra = zebraOn * step(abs(p.y - zy), 1.6) * step(0.5, fract(p.x / 1.1 + 0.25)) * step(ax, 4.0);
    float stopLine = zebraOn * step(abs(p.y - zy + 2.6), 0.18) * step(ax, 4.0) * step(p.x, 0.0);
    float zebraWear = smoothstep(0.2, 0.6, noise(p * vec2(2.5, 3.0) + 55.0)) * (1.0 - 0.7 * track);
    col = mix(col, vec3(0.92, 0.84, 0.52), dash * wear * 0.9);
    col = mix(col, vec3(0.88, 0.88, 0.84), max(zebra, stopLine) * zebraWear * 0.85);
    col = mix(col, base * 0.22, crack * 0.9 * max(dash, zebra));
  }

  return vec4(col, clamp(gloss, 0.0, 1.0));
}

#define ROAD_BODY \
  float eyeDistance = length(worldPosition - EYE_POSITION); \
  int roadStyle = int(userParameters.x + 0.5); \
  float roadHalfWidth = userParameters.y > 0.5 ? userParameters.y : 5.25; \
  float nightGlow = clamp(NIGHT_GLOW, 0.0, 1.0); \
  vec4 surface = roadAlbedo(texcoord, tint.rgb, eyeDistance, FRAG_COORD, roadStyle, roadHalfWidth); \
  vec3 asphalt = surface.rgb; \
  vec3 n = normalize(worldNormal); \
  vec3 view = (EYE_POSITION - worldPosition) / max(eyeDistance, 0.001); \
  vec3 light = AMBIENT; \
  vec3 glint = vec3(0.0); \
  float sunBand = 0.0; \
  for (int i = 0; i < LIGHT_COUNT; i++) { \
    vec3 direction; vec3 radiance; \
    LIGHT(i, worldPosition, direction, radiance); \
    float lit = max(dot(n, direction), 0.0); \
    if (i == 0) { \
      lit *= SHADOW(worldPosition); \
      sunBand = lit > 0.3 ? 1.0 : 0.0; \
      float spec = pow(max(dot(n, normalize(direction + view)), 0.0), 60.0); \
      glint = radiance * step(0.45, spec) * sunBand * surface.a * 0.35; \
      light += radiance * sunBand; \
    } else if (i == 1) { \
      light += radiance * (lit > 0.3 ? 1.0 : 0.0); \
    } else { \
      light += radiance * smoothstep(0.02, 0.55, lit); \
    } \
  } \
  vec3 rgb = asphalt * light + glint; \
  if (nightGlow > 0.01) { \
    float lampSpan = roadStyle == 2 ? 18.0 : 20.0; \
    float lampMod = abs(texcoord.y - floor((texcoord.y + lampSpan * 0.5) / lampSpan) * lampSpan); \
    float curbDist = abs(abs(texcoord.x) - (roadHalfWidth - 1.4)); \
    float pool = smoothstep(7.5, 0.0, length(vec2(curbDist * 1.15, lampMod))); \
    vec3 lampCol = roadStyle == 2 ? vec3(0.95, 0.84, 0.62) : vec3(0.96, 0.76, 0.44); \
    rgb += asphalt * lampCol * pool * nightGlow * (roadStyle == 2 ? 0.55 : 0.42); \
    rgb += lampCol * surface.a * pool * nightGlow * (roadStyle == 2 ? 0.22 : 0.12); \
  } \
  vec2 cellDots = FRAG_COORD / 5.0; \
  float dots = step(length(fract(vec2(cellDots.x - cellDots.y, cellDots.x + cellDots.y) * 0.7071) - 0.5), 0.3); \
  rgb *= 1.0 - 0.25 * dots * (1.0 - sunBand) * (1.0 - 0.45 * nightGlow); \
  RESULT(vec4(FOG(rgb, worldPosition), 1.0));
