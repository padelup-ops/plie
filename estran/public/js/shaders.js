// Les quatre planches de l'estampe : le ciel, l'eau et la roche, les figures, le temps qu'il fait.

const HEAD = `#version 300 es
precision highp float;
precision highp sampler2D;
uniform sampler2D uNoise;
uniform vec2 uRes;      // taille de l'image, en pixels
uniform vec3 uView;     // x monde à gauche, y monde en bas, pixels par unité
uniform float uTime;
uniform float uDawn;
uniform vec3 uTop, uMid, uLow, uFarsea, uSurf, uDeep, uRockA, uRockB, uSand, uGrass, uInk, uMoonC, uFoam;
uniform vec4 uMoon;     // x, y, rayon, force
out vec4 o;
float n1(vec2 p){ return texture(uNoise, p).g; }
vec3 grain(vec3 c, float k){
  // papier et fil du bois
  vec2 p = gl_FragCoord.xy;
  float paper = texture(uNoise, p / 512.0).r;
  float wood = texture(uNoise, vec2(p.x / 1700.0, p.y / 420.0)).b;
  c *= 1.0 + (paper - 0.5) * 0.17;
  c *= 1.0 + (wood - 0.5) * 0.13 * k;
  return c;
}
`;

export const QUAD_VS = `#version 300 es
in vec2 p;
void main(){ gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0); }`;

export const SKY_FS = HEAD + `
uniform float uHorizon;
uniform float uPhase;   // -1..1 : terminateur de la lune
uniform float uShade;   // 1 : dégagée
uniform float uStars;
uniform vec2 uSpan;     // hauteurs du ciel : horizon, haut
void main(){
  vec2 w = uView.xy + gl_FragCoord.xy / uView.z;
  float px = 1.0 / uView.z;
  float h = clamp((w.y - uHorizon) / (uSpan.y - uHorizon), 0.0, 1.0);
  float wob = (n1(vec2(w.x * 0.012, w.y * 0.05)) - 0.5) * 0.10;
  float g = clamp(h + wob, 0.0, 1.0);
  vec3 c = mix(uLow, uMid, smoothstep(0.0, 0.42, g));
  c = mix(c, uTop, smoothstep(0.34, 0.95, g));
  // la bande sombre du haut, essuyée au chiffon
  c = mix(c, uTop * 0.62, smoothstep(0.86, 1.05, h + wob * 0.6) * 0.8);

  // étoiles
  vec2 sp = w * 1.55;
  vec2 id = floor(sp);
  vec4 r = textureLod(uNoise, (id + 0.5) / 256.0, 0.0);
  vec2 q = fract(sp) - 0.2 - 0.6 * r.ra;
  float tw = 0.75 + 0.25 * sin(uTime * (0.7 + r.a * 1.6) + r.r * 40.0);
  float st = step(0.60, r.a) * smoothstep(0.055 * (0.35 + r.r) + px, 0.0, length(q)) * tw;
  float md = distance(w, uMoon.xy);
  c += st * uStars * smoothstep(0.12, 0.5, h) * smoothstep(uMoon.z * 1.6, uMoon.z * 4.5, md) * (1.0 - uDawn) * vec3(1.0, 0.95, 0.82);

  // lune et halo
  float R = uMoon.z;
  float glow = uShade * (0.35 + 0.65 * uMoon.w);
  c += uMoonC * (0.34 * exp(-max(md - R, 0.0) / (R * 1.1)) + 0.12 * exp(-max(md - R, 0.0) / (R * 4.0))) * glow * (1.0 - 0.5 * uDawn);
  float ring = smoothstep(0.03 + px, 0.0, abs(md - R * 1.75)) * 0.10 * glow;
  c += ring * uMoonC;
  if (md < R + px * 1.5) {
    vec2 m = (w - uMoon.xy) / R;
    float edge = sqrt(max(0.0, 1.0 - m.y * m.y));
    float lit = uPhase >= 0.0 ? smoothstep(-0.05, 0.05, m.x - edge * (1.0 - 2.0 * uPhase))
                              : smoothstep(-0.05, 0.05, -m.x - edge * (1.0 + 2.0 * uPhase));
    float maria = smoothstep(0.52, 0.60, n1(m * 0.10 + vec2(0.62, 0.21))) * 0.13 + smoothstep(0.56, 0.60, n1(m * 0.26 + vec2(0.1, 0.8))) * 0.05;
    vec3 mc = min(uMoonC * 1.12, vec3(1.08)) * (1.0 - maria * vec3(0.8, 0.95, 1.25)) * (1.0 - 0.07 * dot(m, m));
    vec3 dark = mix(uMid, uMoonC, 0.22);
    mc = mix(dark, mc, lit);
    mc = mix(mc, uLow, uDawn * 0.45);
    c = mix(c, mc, smoothstep(R + px, R - px, md));
  }

  // mer lointaine
  if (w.y < uHorizon) {
    float d = uHorizon - w.y;
    vec3 s = mix(mix(uFarsea, uLow, 0.35), uFarsea * 0.8, smoothstep(0.0, 1.5, d));
    float row = floor(d * (7.0 / (0.35 + d * 0.5)));
    float dash = n1(vec2(w.x * 0.05 + row * 0.37 + uTime * 0.004 * (1.0 + mod(row, 3.0)), row * 0.13));
    s = mix(s, s * 0.82, smoothstep(0.54, 0.56, dash) * 0.7);
    float path = exp(-pow((w.x - uMoon.x) / (0.5 + d * 0.55), 2.0)) * uShade * uMoon.w;
    s = mix(s, uMoonC, smoothstep(0.50, 0.53, dash + path * 0.16) * path * 0.85);
    c = mix(c, s, smoothstep(0.0, px * 1.5, d));
  }
  o = vec4(grain(c, 1.0), 1.0);
}`;

export const SEA_FS = HEAD + `
uniform sampler2D uData;  // ligne 0 : sol, surface, courant, écume ; ligne 1 : mouillé, dérive A, dérive B, -
uniform vec4 uWorld;      // largeur du monde, nb de cases, mélange A/B, neige
uniform float uShade;
uniform float uSeed;       // décale le grain de la roche d'une nuit à l'autre
vec4 at(float i, int row){ return texelFetch(uData, ivec2(clamp(int(i), 0, int(uWorld.y) - 1), row), 0); }
vec4 smp(float x, int row){
  float p = x / uWorld.x * uWorld.y - 0.5;
  float i = floor(p); float f = p - i;
  // spline quadratique uniforme : lisse, sans dépasser
  float f0 = 0.5 * (1.0 - f) * (1.0 - f), f2 = 0.5 * f * f;
  float f1 = 1.0 - f0 - f2;
  return at(i, row) * (f0 + 0.0) + at(i + 1.0, row) * f1 + at(i + 2.0, row) * f2;
}
void main(){
  vec2 w = uView.xy + gl_FragCoord.xy / uView.z;
  float px = 1.0 / uView.z;
  vec4 a = smp(w.x - 0.05, 0);
  float z = a.x, eta = a.y, foam = a.w;
  if (w.y > max(z, eta) + 0.2) discard;
  vec4 b = smp(w.x - 0.05, 1);
  float sl = (smp(w.x + 0.05, 0).x - smp(w.x - 0.15, 0).x) / 0.2;
  float il = 1.0 / sqrt(1.0 + sl * sl);
  vec2 nrm = vec2(-sl, 1.0) * il;
  float nz = n1((w + uSeed) * vec2(0.045, 0.06));
  float nf = n1((w + uSeed) * vec2(0.21, 0.26));
  vec3 c; float alpha = 0.0;

  float dg = (z - w.y) * il;                 // distance sous le sol
  float dsoft = 9.0;                          // la même, sans cassure dans les creux
  if (w.y < z) for (int i = -7; i <= 7; i++) {
    float o2 = float(i) * 0.34;
    float zi = at(floor((w.x + o2) / uWorld.x * uWorld.y), 0).x;
    dsoft = min(dsoft, length(vec2(o2, zi - w.y)));
  }
  float d = eta - w.y;                        // profondeur d'eau
  float adv = mix(n1(vec2((w.x - b.y) * 0.16, w.y * 0.5 + uTime * 0.01)), n1(vec2((w.x - b.z) * 0.16 + 0.5, w.y * 0.5 + uTime * 0.01)), uWorld.z);

  // --- eau ---
  if (d > -px && dg < px) {
    float k = d + (nz - 0.5) * 0.7;
    vec3 s = mix(uSurf, uDeep, smoothstep(0.05, 2.9, k));
    s = mix(s, uDeep * 0.75, smoothstep(2.6, 5.0, k));
    // lignes gravées qui suivent la surface et dérivent avec le courant
    float wave = d + (adv - 0.5) * 0.26;
    float L = 0.0;
    float dep = 0.13;
    for (int i = 0; i < 6; i++) {
      float fi = float(i);
      float br = n1(vec2((w.x - mix(b.y, b.z, uWorld.z)) * 0.09 + fi * 0.31, fi * 0.17 + 0.05));
      float on = smoothstep(0.47, 0.53, br + 0.05 - fi * 0.006);
      float th = 0.016 * (1.0 + 0.8 * br);
      L += on * smoothstep(th + px, th * 0.4, abs(wave - dep)) * (1.0 - fi * 0.13);
      dep = dep * 1.55 + 0.10;
    }
    s = mix(s, mix(uSurf, uFoam, 0.45), min(L, 1.0) * 0.6);
    // clair de lune
    float beam = exp(-pow((w.x - uMoon.x) / (1.25 + d * 0.12), 2.0)) * uShade * uMoon.w;
    s += uMoonC * beam * 0.20 * exp(-d * 0.55);
    float row = floor((w.y - eta * 0.35) * 7.0);
    float dash = n1(vec2(w.x * 0.055 + row * 0.271 + uTime * 0.012 * (mod(row, 2.0) * 2.0 - 1.0), row * 0.137));
    float gl = smoothstep(0.545, 0.565, dash + beam * 0.10 - d * 0.02) * smoothstep(0.12, 0.3, d);
    float bar = abs(fract((w.y - eta * 0.35) * 7.0) - 0.5) * 2.0;
    s = mix(s, mix(uMoonC, uSurf, 0.12), gl * smoothstep(0.62, 0.40, bar) * smoothstep(0.08, 0.5, beam) * 0.62);
    alpha = mix(0.80, 0.965, smoothstep(0.0, 2.2, d));
    // écume
    float fo = foam * (0.55 + 0.9 * nf);
    float crest = 0.035 + 0.05 * min(foam, 1.0);
    float fm = smoothstep(crest + px, crest - px, d);
    fm = max(fm, smoothstep(0.42, 0.5, fo * (0.65 + adv * 0.7) - d * 1.35));
    s = mix(s, uFoam, fm * 0.94);
    alpha = mix(alpha, 1.0, fm);
    alpha *= smoothstep(-px, px, d);
    c = s;
  }

  // --- roche, sable, herbe, neige ---
  if (dg > -px) {
    float lum = clamp(dot(nrm, normalize(uMoon.xy - w)), 0.0, 1.0);
    float dd = max(dsoft, dg * 0.5) + (nz - 0.5) * 0.9;
    vec3 r = mix(uRockA, uRockB, smoothstep(0.15, 1.9, dd));
    r = mix(r, uRockB * 0.72, smoothstep(2.0, 6.0, dd));
    // strates taillées à la gouge
    float t = w.y * 2.1 + nz * 2.1 + w.x * 0.10;
    float cut = abs(fract(t) - 0.5) * 2.0;
    float wd = fwidth(t) * 2.0;
    float line = smoothstep(0.10 + wd, 0.10, cut) * smoothstep(0.42, 0.56, n1(vec2((w.x + uSeed) * 0.13, floor(t) * 0.21)));
    r = mix(r, uRockB * 0.55, line * 0.65 * smoothstep(0.08, 0.3, dg));
    // facettes claires du côté de la lune
    float fac = smoothstep(0.53, 0.56, nf + (lum - 0.6) * 0.12) * smoothstep(1.1, 0.0, dg);
    r = mix(r, uRockA * 1.22, fac * 0.55);
    float flatness = smoothstep(1.15, 0.45, abs(sl));
    float high = smoothstep(4.2, 4.7, z + (nf - 0.5) * 0.5);
    float cover = 0.20 * flatness + 0.05 + (nf - 0.5) * 0.16;
    vec3 cov = mix(uSand, uGrass, high);
    cov *= 0.86 + 0.24 * lum;
    float dots = smoothstep(0.62, 0.66, texture(uNoise, w * 0.07).a) * (1.0 - high);
    cov = mix(cov, cov * 0.78, dots * 0.6);
    float wet = b.x;
    cov = mix(cov, cov * vec3(0.60, 0.66, 0.74), wet);
    r = mix(r, r * vec3(0.72, 0.78, 0.86), wet * smoothstep(0.5, 0.0, dg));
    r = mix(r, cov, smoothstep(cover + px, cover - px, dg) * smoothstep(0.1, 0.45, flatness + high * 0.5));
    // neige : elle fond là où la mer est passée
    float snow = uWorld.w * (1.0 - smoothstep(0.02, 0.4, wet)) * smoothstep(2.2, 0.7, abs(sl));
    float sd = 0.24 * snow + (nf - 0.5) * 0.14 * snow;
    r = mix(r, mix(vec3(0.95, 0.95, 0.99), uSurf, 0.25 * (1.0 - lum) + smoothstep(0.0, 0.26, dg) * 0.3), smoothstep(sd + px, sd - px, dg) * step(0.02, snow));
    // liseré : lumière, puis trait noir
    r = mix(r, mix(cov, uMoonC, 0.55), smoothstep(0.085 + px, 0.05, dg) * lum * (0.25 + 0.5 * uMoon.w * uShade) * (1.0 - wet * 0.6));
    r = mix(r, uInk, smoothstep(0.022 + px, 0.022 - px * 0.5, dg));
    // sous l'eau, la roche prend la couleur de la mer
    float under = clamp(d * 0.9, 0.0, 1.0) * step(0.0, d);
    r = mix(r, mix(uSurf, uDeep, 0.65), under * (0.40 - 0.1 * smoothstep(0.0, 2.0, dg)));
    float m = smoothstep(-px, px, dg);
    c = alpha > 0.0 ? mix(c, r, m) : r;
    alpha = max(alpha * (1.0 - m), 0.0) + m;
  }
  if (alpha <= 0.0) discard;
  c = mix(c, c * vec3(1.12, 1.04, 0.95) + vec3(0.05, 0.03, 0.0), uDawn * 0.6);
  c = grain(c, 0.55);
  o = vec4(c * alpha, alpha);
}`;

export const SPRITE_VS = `#version 300 es
in vec2 aPos; in vec2 aUv; in vec4 aCol;
uniform vec3 uView; uniform vec2 uRes;
out vec2 vUv; out vec4 vCol;
void main(){
  vUv = aUv; vCol = aCol;
  vec2 s = (aPos - uView.xy) * uView.z / uRes;
  gl_Position = vec4(s * 2.0 - 1.0, 0.0, 1.0);
}`;

// aCol : teinte (rgb) et opacité. Une teinte > 1 éclaire : lampes, étoiles.
export const SPRITE_FS = HEAD + `
uniform sampler2D uAtlas;
in vec2 vUv; in vec4 vCol;
void main(){
  vec4 t = texture(uAtlas, vUv);
  vec3 c = t.rgb * vCol.rgb;
  c = mix(c, c * vec3(1.12, 1.04, 0.95) + vec3(0.05, 0.03, 0.0) * t.a, uDawn * 0.6);
  // opacité négative : lumière ajoutée (lampes, halos)
  o = vCol.a < 0.0 ? vec4(c * -vCol.a, 0.0) : vec4(grain(c, 0.35), t.a) * vCol.a;
}`;

export const WEATHER_FS = HEAD + `
uniform float uKind;
void main(){
  vec2 w = uView.xy + gl_FragCoord.xy / uView.z;
  float a = 0.0;
  float px = 1.0 / uView.z;
  vec3 c = uFoam;
  if (uKind < 1.5) {
    // pluie : des traits obliques, comme chez Hiroshige
    for (int i = 0; i < 3; i++) {
      float fi = float(i);
      vec2 p = w * (1.0 + fi * 0.45);
      p.x += p.y * 0.20;
      float col = floor(p.x * 5.0);
      vec4 r = textureLod(uNoise, vec2((col + 0.5) / 256.0, 0.13 + fi * 0.29), 0.0);
      float y = fract(p.y * 0.13 + uTime * (1.15 + r.a * 0.5) + r.r * 7.0);
      float x = abs(fract(p.x * 5.0) - 0.5);
      a += smoothstep(max(0.075, px * 6.0 * (1.0 + fi * 0.45)), 0.0, x) * step(0.45, r.a) * smoothstep(0.0, 0.05, y) * smoothstep(0.34, 0.2, y) * (0.30 - fi * 0.07);
    }
  } else {
    for (int i = 0; i < 4; i++) {
      float fi = float(i);
      vec2 p = w * (0.9 + fi * 0.5);
      p.y += uTime * (0.55 + fi * 0.12);
      p.x += sin(uTime * 0.35 + fi * 2.0 + p.y * 0.35) * 0.5 + uTime * 0.12;
      vec2 id = floor(p);
      vec4 r = textureLod(uNoise, (id + 0.5 + fi * 37.0) / 256.0, 0.0);
      float s = 0.035 + 0.04 * r.r;
      a += step(0.60, r.a) * smoothstep(s + 0.02, s - 0.01, length(fract(p) - 0.25 - 0.5 * r.ra)) * (0.95 - fi * 0.16);
    }
    c = vec3(0.98, 0.98, 1.0);
  }
  a = min(a, 1.0);
  o = vec4(c * a, a);
}`;
