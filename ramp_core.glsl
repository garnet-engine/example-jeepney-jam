// Cel-shading ramps shared by the toon, person and hair shaders (spliced in
// ahead of each core by `Paint.shader`). One ramp per material class (the
// Finish enum: 0 paint, 1 metal, 2 chrome, 3 cloth, 4 skin, 5 wood,
// 6 plaster, 7 glass, 8 plastic, 9 hair), as cel-shaded games author them:
//
// - bands: full light above lit 0.42, a mid tone (0.62) above 0.08, shade
//   below; each class sets how soft its terminators are (skin and plaster
//   blend a little, metal and hair snap);
// - shade tint: the shaded side shifts hue rather than only darkening, cool
//   and violet on paint, cloth and plaster, steel blue on metal, warm rose on
//   skin (light scattered under it) and warm brown on wood. The mid band
//   takes part of the shift.

// Terminator half-width in lit units.
float toonSoftness(int finish) {
  if (finish == 4) return 0.1;
  if (finish == 6 || finish == 3) return 0.035;
  if (finish == 5 || finish == 0 || finish == 8) return 0.02;
  return 0.004;
}

// The sun's band for a finish: 0 shade, 0.62 mid, 1 lit.
float toonBand(int finish, float lit) {
  float s = toonSoftness(finish);
  return 0.62 * smoothstep(0.08 - s, 0.08 + s, lit) + 0.38 * smoothstep(0.42 - s, 0.42 + s, lit);
}

// Multiplier on the shaded colour (linear RGB), about luminance-neutral.
vec3 toonShadeTint(int finish) {
  if (finish == 4) return vec3(1.16, 0.86, 0.86);
  if (finish == 5) return vec3(1.08, 0.94, 0.86);
  if (finish == 9) return vec3(1.04, 0.90, 1.10);
  if (finish == 1 || finish == 2) return vec3(0.86, 0.96, 1.22);
  if (finish == 3) return vec3(0.94, 0.88, 1.22);
  return vec3(0.90, 0.92, 1.20);
}

// Applies the shade tint for a sun band.
vec3 toonShade(int finish, float band) {
  return mix(toonShadeTint(finish), vec3(1.0), band);
}
