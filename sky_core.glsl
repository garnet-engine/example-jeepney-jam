// Shared sky-dome body for the OpenGL and Metal wrappers.
// Inputs: tint.rgb is the zenith colour, userParameters.w a clock in seconds
// that drifts the clouds. The horizon is the fog's colour along the view,
// sunlight scattered in and all (FOG_COLOR), so the skyline melts into the
// haze and the haze glows round the sun the same in the sky as in the
// street. The first light is the sun. No fog: the dome is the fog's backdrop.
float skyHash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float skyNoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(skyHash(i), skyHash(i + vec2(1.0, 0.0)), u.x),
             mix(skyHash(i + vec2(0.0, 1.0)), skyHash(i + vec2(1.0, 1.0)), u.x), u.y);
}
// Billowy noise: the abs fold rounds the lobes into puffs.
float skyPuffs(vec2 p) {
  float total = 0.0;
  float amplitude = 0.55;
  for (int i = 0; i < 4; i++) {
    total += amplitude * skyNoise(p);
    p = vec2(p.x * 1.6 - p.y * 1.2, p.x * 1.2 + p.y * 1.6) + vec2(3.1, 7.7);
    amplitude *= 0.47;
  }
  return total;
}
// Rotated dot screen in pixels; `amount` 0..1 grows the dots.
float skyDots(vec2 frag, float amount, float size) {
  vec2 cell = frag / size;
  vec2 r = vec2(cell.x - cell.y, cell.x + cell.y) * 0.7071;
  return step(length(fract(r) - 0.5), 0.62 * sqrt(clamp(amount, 0.0, 1.0)));
}

vec3 skyColour(vec3 dir, vec3 sunDir, vec3 sunRadiance, vec3 zenith, vec3 horizon, float nightAmt, float sunVis, float time, vec2 frag) {
  float up = clamp(dir.y, 0.0, 1.0);
  vec3 sunTint = sunRadiance / max(max(sunRadiance.r, sunRadiance.g), max(sunRadiance.b, 0.001));

  // Gradient, posterized into soft comic bands.
  float g = smoothstep(0.0, 0.9, pow(up, 0.65));
  g = mix(g, floor(g * 6.0 + 0.5) / 6.0, 0.45);
  vec3 col = mix(horizon, zenith, g);
  // A warm smog band hugging the rooftops during day/sunset; softens at night.
  float smog = smoothstep(0.0, 0.035, up) * smoothstep(0.2, 0.05, up) * (1.0 - nightAmt * 0.7);
  col = mix(col, horizon * vec3(0.9, 0.84, 0.76), smog * 0.45);
  // Print screen deepening toward the zenith.
  col = mix(col, zenith * 0.8, skyDots(frag, smoothstep(0.35, 1.0, g) * 0.45, 7.0) * 0.4);

  // Stars & comic moon at twilight / night.
  if (nightAmt > 0.02 && up > 0.04) {
    float starFade = smoothstep(0.15, 0.82, nightAmt) * smoothstep(0.04, 0.22, up);
    vec2 sp = dir.xz / (up + 0.22) * 34.0;
    vec2 si = floor(sp);
    vec2 sf = fract(sp) - 0.5;
    float h0 = skyHash(si);
    if (h0 > 0.945) {
      vec2 jitter = (vec2(skyHash(si + 7.1), skyHash(si + 19.3)) - 0.5) * 0.55;
      float r = length(sf - jitter);
      float twinkle = 0.65 + 0.35 * sin(time * (1.8 + h0 * 3.0) + h0 * 40.0);
      float star = (1.0 - smoothstep(0.03, 0.11, r)) * starFade * twinkle;
      vec3 starCol = h0 > 0.98 ? vec3(1.0, 0.94, 0.76) : vec3(0.88, 0.94, 1.0);
      col += starCol * star * 1.15;
    }
    vec3 moonDir = normalize(vec3(0.36, 0.66, 0.56));
    float md = dot(dir, moonDir);
    float moonFade = smoothstep(0.12, 0.72, nightAmt);
    float moonHalo = smoothstep(0.90, 0.996, md);
    col += vec3(0.58, 0.72, 1.0) * moonHalo * moonHalo * 0.45 * moonFade;
    col = mix(col, vec3(0.08, 0.09, 0.16), smoothstep(0.9960, 0.9967, md) * moonFade);
    col = mix(col, vec3(0.96, 0.97, 1.0), smoothstep(0.9972, 0.9977, md) * moonFade);
  }

  // Sun: glow, a comic ray burst and an inked disc (faded out at night).
  if (sunVis > 0.01) {
    float sd = dot(dir, sunDir);
    float glow = smoothstep(0.7, 1.0, sd);
    col = mix(col, mix(col, sunTint, 0.55) + vec3(0.08), glow * glow * 0.75 * sunVis);
    vec3 side = cross(sunDir, vec3(0.0, 1.0, 0.0));
    side = side / max(length(side), 0.0001);
    vec3 lift = cross(side, sunDir);
    float a = dot(dir, side);
    float b = dot(dir, lift);
    float pseudo = a / (abs(a) + abs(b) + 0.00001);
    float angle = b >= 0.0 ? 1.0 - pseudo : 3.0 + pseudo;
    float ray = step(0.5, fract(angle * 5.0 + time * 0.004));
    col = mix(col, col + sunTint * 0.14, ray * smoothstep(0.82, 0.985, sd) * smoothstep(0.9985, 0.993, sd) * sunVis);
    vec3 disc = mix(vec3(1.0, 0.98, 0.85), sunTint, 0.25);
    col = mix(col, vec3(0.07, 0.05, 0.09), smoothstep(0.9955, 0.9962, sd) * sunVis);
    col = mix(col, disc, smoothstep(0.9969, 0.9974, sd) * sunVis);
  }

  // Clouds on a plane overhead, drifting.
  float mask = smoothstep(0.005, 0.12, up);
  float lifted = up + 0.08;
  vec2 radial = dir.xz / max(length(dir.xz), 0.001);
  vec2 uv = dir.xz / lifted * 1.5 + vec2(time * 0.03, time * 0.012);
  // Gather the puffs into banks with clear sky between them.
  float bank = smoothstep(0.3, 0.65, skyNoise(uv * 0.3 + vec2(11.0, 3.0)));
  float threshold = 0.56 - 0.04 * mask + 0.12 * (1.0 - bank);
  float c = skyPuffs(uv);
  if (mask > 0.0 && c > threshold - 0.02) {
    float above = skyPuffs(uv - radial * 0.3);
    float dens = c - threshold;
    // Cel lighting: lit where the puff thins out toward the zenith (its top),
    // shaded where it thickens below.
    float light = 0.6 + (c - above) * 5.0 + dens * 3.0;
    vec3 dayLit = mix(vec3(1.0, 1.0, 0.98), sunTint, 0.15);
    vec3 nightLit = mix(zenith * 1.6 + vec3(0.14, 0.18, 0.28), horizon * 1.1, 0.35);
    vec3 lit = mix(dayLit, nightLit, nightAmt);
    vec3 shade = mix(lit, mix(zenith, vec3(0.5, 0.5, 0.72) * (1.0 - 0.65 * nightAmt), 0.4), 0.5);
    vec3 mid = mix(lit, shade, 0.4);
    vec3 body = light > 0.62 ? lit : (light > 0.34 ? mid : shade);
    // Halftone on the undersides.
    float under = clamp((0.5 - light) * 2.2, 0.0, 1.0);
    body = mix(body, shade * 0.8, skyDots(frag, under, 5.0) * 0.6);
    // Ink edge, thinner and fainter toward the horizon so it never crawls.
    float inkWidth = 0.012 + 0.018 * mask;
    float cover = smoothstep(-0.004, 0.004, dens);
    float ink = 1.0 - smoothstep(inkWidth, inkWidth + 0.006, dens);
    body = mix(body, vec3(0.08, 0.07, 0.14), ink * 0.9);
    col = mix(col, body, cover * mask * (1.0 - 0.22 * nightAmt));
  }
  // Thin high cirrus streaks.
  float streak = skyNoise(vec2(uv.x * 0.35 + uv.y * 0.2, uv.y * 3.5 - uv.x * 0.6) + 40.0);
  vec3 cirrusCol = mix(vec3(1.0), vec3(0.32, 0.38, 0.58), nightAmt);
  col = mix(col, mix(col, cirrusCol, 0.35), step(0.78, streak) * mask * step(c, threshold - 0.02) * 0.8 * (1.0 - 0.55 * nightAmt));
  return col;
}

#define SKY_BODY \
  vec3 dir = normalize(worldPosition - EYE_POSITION); \
  vec3 sunDir; vec3 sunRadiance; \
  LIGHT(0, worldPosition, sunDir, sunRadiance); \
  vec3 rgb = skyColour(dir, sunDir, sunRadiance, tint.rgb, FOG_COLOR(dir), clamp(userParameters.x, 0.0, 1.0), clamp(userParameters.y, 0.0, 1.0), userParameters.w, FRAG_COORD); \
  RESULT(vec4(rgb, 1.0));
