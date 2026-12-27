#include <metal_stdlib>
using namespace metal;

// Les effets d'énergie, calculés pixel par pixel. Chaque effet est dessiné sur un rectangle (centre, demi-taille,
// rotation, en pixels de l'image) dans un calque à part, noir au départ, où tout s'additionne ; le calque est
// ensuite posé en lumière sur l'image. `v` va de -1 à 1 sur le rectangle, y vers le bas.

struct FxU {
    float2 uC;      // centre du rectangle
    float2 uH;      // demi-taille
    float2 uRes;    // taille de l'image
    float uRot;
    float t;
    float lv;       // intensité
    float pad0, pad1, pad2;
    float4 cA, cB, cC, cD;
    float4 p;       // réglages propres à chaque effet
    float4 uM;      // où se trouve la prise de vue dans l'image : origine, 1 / taille
    float4 uK;      // x : pixels d'image par pixel du calque ; z : image en miroir ; w : 1 s'il y a une silhouette
};

struct FxV {
    float4 position [[position]];
    float2 v;
};

vertex FxV fxVertex(uint vid [[vertex_id]], constant FxU &u [[buffer(0)]]) {
    const float2 corners[4] = { float2(-1, -1), float2(1, -1), float2(-1, 1), float2(1, 1) };
    float2 a = corners[vid];
    float2 q = a * u.uH;
    float c = cos(u.uRot), s = sin(u.uRot);
    q = float2(q.x * c - q.y * s, q.x * s + q.y * c) + u.uC;
    FxV o;
    o.v = a;
    o.position = float4(q.x / u.uRes.x * 2.0 - 1.0, 1.0 - q.y / u.uRes.y * 2.0, 0.0, 1.0);
    return o;
}

// smoothstep, y compris quand la première borne est la plus grande (le résultat s'inverse alors).
static inline float ss(float e0, float e1, float x) {
    float k = clamp((x - e0) / (e1 - e0), 0.0, 1.0);
    return k * k * (3.0 - 2.0 * k);
}
static inline float2 gmod(float2 x, float2 y) { return x - y * floor(x / y); }

static float hash(float2 q) {
    q = fract(q * float2(123.34, 456.21));
    q += dot(q, q + 45.32);
    return fract(q.x * q.y);
}
static float noise(float2 q) {
    float2 i = floor(q), f = fract(q);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + float2(1.0, 0.0)), f.x), mix(hash(i + float2(0.0, 1.0)), hash(i + float2(1.0, 1.0)), f.x), f.y);
}
static float fbm(float2 q) {
    float a = 0.5, s = 0.0;
    for (int i = 0; i < 4; i++) { s += a * noise(q); q = q * 2.03 + float2(1.7, 9.2); a *= 0.5; }
    return s;
}

// La silhouette : nette dans la première texture ; dans la seconde, très floue (quelques points seulement, que la
// lecture étire d'un point à l'autre).
static inline float maskSharp(texture2d<float> m, sampler s, float2 uv) { return m.sample(s, uv, level(0.0)).r; }
static inline float maskWide(texture2d<float> mw, sampler s, float2 uv) { return mw.sample(s, uv, level(0.0)).r; }

// La silhouette sous ce pixel : x = le corps, y = le même, très flou. Zéro partout quand on ne connaît pas le corps.
static float2 bodyAt(float2 fragPos, constant FxU &u, texture2d<float> m, texture2d<float> mw, sampler s) {
    if (u.uK.w < 0.5) return float2(0.0);
    float2 px = fragPos * u.uK.x;
    float2 uv = (px - u.uM.xy) * u.uM.zw;
    if (u.uK.z > 0.5) uv.x = 1.0 - uv.x;
    return float2(maskSharp(m, s, uv), maskWide(mw, s, uv));
}

// La fin de chaque décor plein écran : il s'ouvre en cercle (p.xy centre, p.z rayon, p.w largeur du bord, en pixels),
// la personne en est exclue et son contour en prend la lumière.
static float3 scene(float3 col, float2 px, float2 b, constant FxU &u) {
    float4 p = u.p;
    float3 cA = u.cA.rgb, cB = u.cB.rgb;
    float d = length(px - p.xy);
    float inC = ss(p.z, p.z - p.w, d), rim = exp(-pow((d - p.z) / p.w, 2.0));
    float keep = 1.0 - ss(0.3, 0.6, b.x);
    float outline = ss(0.25, 0.55, b.x) * (1.0 - ss(0.7, 0.98, b.x));
    return (col * keep + cA * outline * 0.55 + cB * b.y * keep * 0.22) * inC + mix(cA, float3(1.0), 0.45) * rim * 1.3 * keep;
}

// ---------------------------------------------------------------------------------------------------------------
// Une sphère d'énergie qui tourne : des fils de lumière courent autour sur des orbites penchées, devant et derrière,
// un tourbillon s'enroule vers un cœur blanc, et la rotation arrache des volutes à la surface.
// p.x vitesse, p.y quantité de fils, p.z quantité de volutes

static float3 rx(float3 q, float a) { float c = cos(a), s = sin(a); return float3(q.x, q.y * c - q.z * s, q.y * s + q.z * c); }
static float3 ry(float3 q, float a) { float c = cos(a), s = sin(a); return float3(q.x * c + q.z * s, q.y, -q.x * s + q.z * c); }
static float3 rz(float3 q, float a) { float c = cos(a), s = sin(a); return float3(q.x * c - q.y * s, q.x * s + q.y * c, q.z); }
static float threads(float3 n, float tt) {
    float s = 0.0;
    for (int i = 0; i < 12; i++) {
        float k = float(i);
        float3 q = rz(rx(ry(n, k * 2.4 + tt * 0.35), k * 1.3 + 0.5), k * 0.7 + tt * 0.2);
        float lon = atan2(q.z, q.x), lat = q.y + 0.07 * sin(lon * 2.0 + k * 1.9);
        float band = exp(-lat * lat * (260.0 + 150.0 * sin(k * 3.1)));
        float h = fract(lon / 6.28318 - tt * (0.9 + 0.16 * k) + k * 0.37);
        s += band * (0.08 + 1.9 * pow(h, 3.0) * ss(1.0, 0.9, h));
    }
    return s;
}

fragment float4 fxOrb(FxV in [[stage_in]], constant FxU &u [[buffer(0)]]) {
    float t = u.t, lv = u.lv; float4 p = u.p; float3 cA = u.cA.rgb, cB = u.cB.rgb; float2 v = in.v;
    float2 q = v * 3.0; float r = length(q), tt = t * p.x, a = atan2(q.y, q.x);
    float3 col = float3(0.0);
    float inside = ss(1.0, 0.965, r);
    if (r < 1.0) {
        float z = sqrt(1.0 - r * r);
        float front = threads(float3(q, z), tt), back = threads(float3(q.x, q.y, -z), tt + 3.0);
        float tw = fbm(q * 2.2 + float2(tt * 0.5, -tt * 0.35));
        float vort = pow(0.5 + 0.5 * sin(a * 3.0 - log(r + 0.05) * 4.5 - tt * 8.0 + tw * 2.5), 4.0) * (1.0 - r);
        float core = exp(-r * r * 10.0), halo = exp(-r * r * 2.4), rim = pow(r, 7.0);
        col = cB * (0.3 + 0.3 * tw + 0.45 * rim)
            + cA * (0.16 + 0.3 * tw * tw + halo * 0.7 + vort * 1.1 + rim * 0.7 + back * 0.45)
            + mix(cA, float3(1.0), 0.8) * front * 1.25 * p.y
            + float3(1.0) * (core * 2.6 + vort * halo * 0.9);
        col *= inside;
    }
    float o = max(r - 0.97, 0.0);
    float wn = fbm(q * 1.5 + float2(tt * 0.3, 0.0));
    float lr = log(max(r, 1e-4));
    float arm1 = pow(0.5 + 0.5 * sin(a * 2.0 + lr * 9.0 - tt * 5.0 + wn * 3.0), 9.0);
    float arm2 = pow(0.5 + 0.5 * sin(a * 3.0 + lr * 6.0 - tt * 3.4 + wn * 4.0 + 2.0), 12.0);
    float outer = 1.0 - inside;
    col += (cA * exp(-o * 11.0) * 0.95 + cB * exp(-o * 3.4) * 0.5) * outer;
    col += (cA * arm1 * 0.9 + mix(cB, cA, 0.4) * arm2 * 0.7) * exp(-o * 3.6) * ss(0.97, 1.15, r) * p.z;
    col = 1.0 - exp(-col * 1.5);
    return float4(col * lv * ss(3.0, 2.1, r), 1.0);
}

// ---------------------------------------------------------------------------------------------------------------
// Un faisceau : un cœur blanc étroit, des traînées d'énergie qui le parcourent, des filaments enroulés autour,
// un bord déchiqueté, et un renflement là où il quitte les mains.
// p.x longueur en largeurs de faisceau, p.y 1 = deux brins de couleur (cC, cD) s'enroulent autour

fragment float4 fxBeam(FxV in [[stage_in]], constant FxU &u [[buffer(0)]]) {
    float t = u.t, lv = u.lv; float4 p = u.p; float3 cA = u.cA.rgb, cB = u.cB.rgb, cC = u.cC.rgb, cD = u.cD.rgb; float2 v = in.v;
    float x = mix(-3.0, p.x, v.x * 0.5 + 0.5), y = v.y * 3.0, fl = t * 6.0;
    float n1 = fbm(float2(x * 0.2 - fl, y * 2.8));
    float n2 = fbm(float2(x * 0.55 - fl * 1.8, y * 7.0 + 3.0));
    float n3 = fbm(float2(x * 0.9 - fl * 2.4, y * 1.4 + 7.0));
    float n4 = noise(float2(x * 0.5 - fl * 3.2, y * 16.0)), n5 = noise(float2(x * 0.35 - fl * 2.3, y * 9.0 + 5.0));
    float lines = pow(1.0 - abs(2.0 * n4 - 1.0), 6.0) + pow(1.0 - abs(2.0 * n5 - 1.0), 5.0);
    float wid = 1.0 + 0.1 * sin(x * 0.8 - t * 16.0) + 0.4 * (n3 - 0.5);
    float d = abs(y) / wid;
    float trunk = ss(-0.3, 1.3, x);
    float core = exp(-d * d * 6.5), mid = exp(-d * d * 2.1), edge = exp(-d * 2.9);
    float streak = pow(n1, 1.6) * 1.6 + pow(n2, 2.6) * 1.5 + lines * 0.7;
    float3 col = mix(cA, float3(1.0), 0.5) * core * (1.5 + 1.3 * n1) + float3(1.0) * exp(-d * d * 22.0) * 0.9
               + cA * mid * (0.45 + streak)
               + cB * edge * (0.2 + 1.1 * n3);
    float grow = ss(0.4, 3.0, x);
    for (int i = 0; i < 2; i++) {
        float k = float(i);
        float o = x * (0.55 + 0.2 * k) - t * (17.0 + 6.0 * k) + k * 2.6 + 2.5 * fbm(float2(x * 0.12 - t * 1.5, k * 9.0));
        float f = y - (1.05 + 0.2 * k) * wid * sin(o);
        col += mix(cA, float3(1.0), 0.5) * exp(-f * f * 90.0) * (0.12 + 0.5 * pow(0.5 + 0.5 * cos(o), 2.0)) * grow;
    }
    col *= trunk;
    float hr = length(float2(x * 0.85, y));
    float ha = atan2(y, x), hs = pow(0.5 + 0.5 * sin(ha * 5.0 + hr * 5.0 - t * 12.0), 3.0);
    col += float3(1.0) * exp(-hr * hr * 2.6) * 1.9 + cA * exp(-hr * hr * 0.75) * (0.6 + 0.6 * hs) + cB * exp(-hr * 1.5) * 0.5;
    if (p.y > 0.5) {
        float am = 1.35 * ss(0.0, 3.0, x), o = x * 0.5 - t * 15.0;
        float h1 = y - am * sin(o), h2 = y + am * sin(o);
        col += (cC * (exp(-h1 * h1 * 26.0) * 1.7 * (0.6 + 0.4 * cos(o)) + exp(-abs(h1) * 3.0) * 0.22)
              + cD * (exp(-h2 * h2 * 26.0) * 1.7 * (0.6 - 0.4 * cos(o)) + exp(-abs(h2) * 3.0) * 0.22)) * trunk;
    }
    col = 1.0 - exp(-col * 1.25);
    return float4(col * lv * ss(3.0, 2.0, abs(y)), 1.0);
}

// La même décharge vue de face : un disque de lumière qui fonce sur la caméra, des rayons, des ondes de choc.
fragment float4 fxBlast(FxV in [[stage_in]], constant FxU &u [[buffer(0)]]) {
    float t = u.t, lv = u.lv; float4 p = u.p; float3 cA = u.cA.rgb, cB = u.cB.rgb, cC = u.cC.rgb, cD = u.cD.rgb; float2 v = in.v;
    float2 q = v * 2.2; float r = length(q), a = atan2(q.y, q.x);
    float2 ring = float2(cos(a), sin(a));
    float n = fbm(ring * 3.5 + float2(0.0, r * 1.3 - t * 4.5));
    float n2 = fbm(ring * 9.0 + float2(3.0, r * 2.6 - t * 8.0));
    float spokes = pow(n, 2.0) * 1.9 + pow(n2, 3.0) * 1.8;
    float disc = ss(1.12, 0.72, r), core = exp(-r * r * 5.5);
    float rim = exp(-pow((r - 1.0) * 6.0, 2.0));
    float rings = pow(0.5 + 0.5 * sin(r * 13.0 - t * 24.0), 7.0) * disc;
    float outer = exp(-max(r - 0.9, 0.0) * 2.3);
    float3 col = float3(1.0) * (core * 2.6 + spokes * disc * 0.45 * (1.0 - r * 0.55))
               + cA * (disc * (0.35 + spokes * 0.85) + rim * 1.1 + rings * 0.45 + spokes * outer * (1.0 - disc) * 0.9)
               + cB * (outer * 0.6 + disc * 0.3);
    if (p.y > 0.5) {
        float fade = exp(-max(r - 0.8, 0.0) * 1.8) * ss(0.25, 0.9, r);
        col += cC * pow(0.5 + 0.5 * sin(a * 2.0 - r * 5.0 + t * 8.0), 7.0) * 1.6 * fade;
        col += cD * pow(0.5 + 0.5 * sin(a * 2.0 - r * 5.0 + t * 8.0 + 3.14159), 7.0) * 1.6 * fade;
    }
    col = 1.0 - exp(-col * 1.3);
    return float4(col * lv * ss(2.2, 1.5, r), 1.0);
}

// Un petit soleil : une surface qui bout, un limbe brillant, une couronne de flammes lentes.
fragment float4 fxSun(FxV in [[stage_in]], constant FxU &u [[buffer(0)]]) {
    float t = u.t, lv = u.lv; float3 cA = u.cA.rgb, cB = u.cB.rgb; float2 v = in.v;
    float2 q = v * 2.4; float r = length(q), a = atan2(q.y, q.x);
    float3 col = float3(0.0);
    float inside = ss(1.0, 0.965, r);
    if (r < 1.0) {
        float z = sqrt(1.0 - r * r);
        float2 sp = q / (1.0 + z);
        float n = fbm(sp * 3.5 + float2(t * 0.25, -t * 0.18));
        float n2 = fbm(sp * 7.5 - float2(t * 0.4, 0.0) + n * 1.6);
        float cell = ss(0.25, 0.8, n2);
        col = (mix(cB * 0.85, cA, cell) * (0.6 + 1.3 * cell) + float3(1.0) * pow(n2, 3.5) * 1.3 + cA * pow(r, 3.5) * 1.0 + cA * exp(-r * r * 3.0) * 0.3) * inside;
    }
    float o = max(r - 0.98, 0.0);
    float2 ring = float2(cos(a), sin(a));
    float fl = fbm(ring * 3.2 + float2(0.0, r * 1.3 - t * 1.1));
    float fl2 = fbm(ring * 7.0 + float2(5.0, r * 2.2 - t * 1.8));
    col += (cA * exp(-o * 4.2) * (0.5 + 1.5 * fl) + cB * exp(-o * 1.7) * (0.3 + 0.9 * fl2) + float3(1.0) * exp(-o * 14.0) * 0.7) * (1.0 - inside * 0.9);
    col = 1.0 - exp(-col * 2.1);
    return float4(col * lv * ss(2.4, 1.7, r), 1.0);
}

// Des flammes qui montent d'une silhouette. Le rectangle couvre toute la prise de vue. p.x 1 = image en miroir.
fragment float4 fxFlame(FxV in [[stage_in]], constant FxU &u [[buffer(0)]], texture2d<float> m [[texture(0)]],
        texture2d<float> mw [[texture(1)]], sampler s [[sampler(0)]]) {
    float t = u.t, lv = u.lv; float4 p = u.p; float3 cA = u.cA.rgb, cB = u.cB.rgb; float2 v = in.v;
    float2 uv = v * 0.5 + 0.5; if (p.x > 0.5) uv.x = 1.0 - uv.x;
    float n = fbm(float2(uv.x * 12.0, uv.y * 7.0 + t * 2.2));
    float n2 = fbm(float2(uv.x * 26.0 + 4.0, uv.y * 14.0 + t * 3.8));
    float heat = 0.0;
    for (int i = 0; i < 7; i++) {
        float h = float(i) / 6.0;
        float2 o = float2((n - 0.5) * 0.1 * h, h * (0.04 + 0.34 * n * n2));
        heat = max(heat, maskWide(mw, s, uv + o) * (1.0 - h * 0.72));
    }
    float person = maskSharp(m, s, uv);
    float rim = maskWide(mw, s, uv);
    float fl = clamp(heat * (0.45 + 1.35 * n2) + heat * heat * 0.6 + rim * rim * 0.9 - 0.1, 0.0, 1.6) * (1.0 - ss(0.3, 0.6, person));
    float3 col = cB * ss(0.0, 0.55, fl) * 0.85 + cA * ss(0.3, 0.95, fl) * 1.05 + float3(1.0) * ss(0.95, 1.5, fl) * 0.8;
    col = 1.0 - exp(-col * 1.5);
    return float4(col * lv, 1.0);
}

// Un rayon fin. p.x = sa longueur, pour les pulsations qui le parcourent.
fragment float4 fxRay(FxV in [[stage_in]], constant FxU &u [[buffer(0)]]) {
    float t = u.t, lv = u.lv; float4 p = u.p; float3 cA = u.cA.rgb, cB = u.cB.rgb; float2 v = in.v;
    float x = v.x * 0.5 + 0.5, y = v.y;
    float core = exp(-y * y * 110.0), mid = exp(-y * y * 16.0), gl = exp(-abs(y) * 4.2);
    float pulse = 0.72 + 0.28 * sin(x * p.x - t * 42.0);
    float3 col = float3(1.0) * core * 1.7 + cA * mid * 1.35 * pulse + cB * gl * 0.55;
    return float4(col * lv * ss(1.0, 0.75, abs(y)) * ss(0.0, 0.02, x), 1.0);
}

// Un jet de feu. Il part du bord gauche du rectangle, s'ouvre en cône et se défait en langues.
fragment float4 fxFire(FxV in [[stage_in]], constant FxU &u [[buffer(0)]]) {
    float t = u.t, lv = u.lv; float3 cA = u.cA.rgb, cB = u.cB.rgb; float2 v = in.v;
    float x = v.x * 0.5 + 0.5, y = v.y, fl = t * 3.4;
    float wid = 0.06 + 0.6 * pow(x, 0.82);
    float sway = (fbm(float2(x * 2.4 - fl * 0.55, 3.0)) - 0.5) * 0.55 * x;
    float yy = (y - sway) / wid, d = abs(yy);
    float n1 = fbm(float2(x * 5.0 - fl, yy * 1.3));
    float n2 = fbm(float2(x * 11.0 - fl * 1.8, yy * 2.6 + 7.0));
    float n3 = noise(float2(x * 26.0 - fl * 3.0, yy * 5.0));
    float edge = d + (n1 - 0.5) * (0.5 + 1.3 * x) + (n2 - 0.5) * 0.5;
    float tongues = 1.0 - ss(0.3, 1.0, edge);
    float reach = (1.0 - ss(0.36, 0.9, x + (n1 - 0.45) * 0.6)) * ss(1.0, 0.9, x);
    float start = ss(0.0, 0.04, x);
    float heat = tongues * reach * start * (0.42 + 0.8 * n2 + 0.3 * n3);
    heat += exp(-d * d * 5.0) * pow(1.0 - x, 2.8) * 1.1 * start;
    float3 col = cB * ss(0.03, 0.45, heat) * 1.05 + cA * ss(0.32, 0.9, heat) * 1.05 + float3(1.0, 0.95, 0.78) * ss(1.0, 1.7, heat) * 1.1;
    col = 1.0 - exp(-col * 1.45);
    return float4(col * lv * ss(1.0, 0.86, abs(y)), 1.0);
}

// ---------------------------------------------------------------------------------------------------------------
// Un dôme de vitres à six côtés vu de face. p.xy = où il vient d'être frappé (en rayons du dôme),
// p.z = il y a combien de temps, p.w = jusqu'où il s'est formé.

static float4 hexg(float2 q) {
    float2 r = float2(1.0, 1.7320508), h = r * 0.5;
    float2 a = gmod(q, r) - h, b = gmod(q - h, r) - h;
    float2 g = dot(a, a) < dot(b, b) ? a : b;
    return float4(g, q - g);
}
static float hexd(float2 q) { q = abs(q); return max(dot(q, float2(0.5, 0.8660254)), q.x); }
static float2 unroll(float2 q) { float r = min(length(q), 0.999); return q * (asin(r) / max(r, 1e-4)); }

fragment float4 fxShield(FxV in [[stage_in]], constant FxU &u [[buffer(0)]]) {
    float t = u.t, lv = u.lv; float4 p = u.p; float3 cA = u.cA.rgb, cB = u.cB.rgb; float2 v = in.v;
    float2 q = v * 1.3; float r = length(q), up = ss(0.0, 0.5, p.w);
    float3 col = float3(0.0);
    if (r < 1.0) {
        const float D = 4.4;
        float4 h = hexg(unroll(q) * D);
        float e = hexd(h.xy), cid = hash(floor(h.zw * float2(2.0, 1.1547) + 0.5)), cr = length(h.zw) / D;
        float form = ss(0.0, 0.3, p.w * 1.95 - cr);
        float line = ss(0.4, 0.49, e), inner = ss(0.18, 0.46, e);
        float flick = pow(0.5 + 0.5 * sin(t * (2.0 + 5.0 * cid) + cid * 40.0), 6.0);
        float fres = pow(r, 3.2);
        float hd = length(h.zw / D - unroll(p.xy));
        float ring = exp(-pow((hd - p.z * 2.2) * 7.0, 2.0)) * exp(-p.z * 2.8) + exp(-hd * hd * 30.0) * exp(-p.z * 9.0) * 1.5;
        float sweep = pow(0.5 + 0.5 * sin(q.x * 2.2 + q.y * 3.4 - t * 1.7), 8.0);
        float3 irid = 0.5 + 0.5 * cos(6.28318 * (cid * 0.3 + r * 0.8 - t * 0.07 + float3(0.0, 0.33, 0.67)));
        float3 tint = mix(cA, irid, 0.3);
        col = tint * (line * (0.45 + 0.95 * fres + 0.8 * sweep) + inner * (0.03 + 0.3 * fres) + flick * 0.08 * (1.0 - line))
            + cB * (0.05 + 0.28 * fres)
            + float3(1.0) * (line * (0.1 + 0.6 * sweep * fres) + ring * (0.3 + 1.3 * line))
            + cA * ring * 0.95;
        col *= form;
        col += (cA * 1.2 + float3(0.5)) * exp(-pow((r - 0.985) * 26.0, 2.0)) * up;
    }
    float o = max(r - 1.0, 0.0);
    col += (cA * exp(-o * 9.0) * 0.5 + cB * exp(-o * 3.5) * 0.22) * up * step(1.0, r);
    col = 1.0 - exp(-col * 1.35);
    return float4(col * lv * ss(1.3, 1.12, r), 1.0);
}

// Une lame de lumière tirée de deux doigts : large à la main, effilée jusqu'à la pointe.
fragment float4 fxBlade(FxV in [[stage_in]], constant FxU &u [[buffer(0)]]) {
    float t = u.t, lv = u.lv; float3 cA = u.cA.rgb, cB = u.cB.rgb; float2 v = in.v;
    float x = v.x * 0.5 + 0.5, y = v.y;
    float prof = pow(max(1.0 - x, 0.0), 0.55) * ss(0.0, 0.1, x);
    float d = abs(y) / (0.16 * prof + 0.001);
    float n = noise(float2(x * 9.0 - t * 14.0, y * 30.0));
    float shim = 0.7 + 0.3 * sin(x * 30.0 - t * 26.0);
    float core = exp(-d * d * 2.2), mid = exp(-d * 0.9), halo = exp(-abs(y) * 5.5) * prof;
    float3 col = float3(1.0) * core * 1.6 + cA * (mid * (0.7 + 0.5 * n) * shim + halo * 0.5) + cB * halo * 0.7;
    return float4((1.0 - exp(-col * 1.4)) * lv * ss(1.0, 0.7, abs(y)), 1.0);
}

// Un croissant en vol : une lame courbe et fine, tranchant vers +x, des traits de vitesse derrière elle.
fragment float4 fxCrescent(FxV in [[stage_in]], constant FxU &u [[buffer(0)]]) {
    float t = u.t, lv = u.lv; float3 cA = u.cA.rgb, cB = u.cB.rgb; float2 v = in.v;
    float2 q = v * 1.15 + float2(0.45, 0.0);
    float d1 = length(q) - 1.0, d2 = length(q + float2(0.3526, 0.0)) - 1.1926;
    float th = min(-d1, d2);
    float inC = ss(0.0, 0.035, th), hot = ss(0.012, 0.08, th);
    float close = exp(-max(-th, 0.0) * 11.0) * (1.0 - inC) * pow(max(1.0 - q.y * q.y / 0.9, 0.0), 0.7) * (0.3 + 0.7 * step(0.0, d1));
    float n = noise(float2(q.y * 9.0, t * 9.0));
    float bh = max(-d2, 0.0);
    float lines = pow(noise(float2(q.y * 34.0, q.x * 1.1 + t * 14.0)), 2.5);
    float taper = pow(max(1.0 - q.y * q.y / 0.8, 0.0), 1.5);
    float trail = exp(-bh * 7.5) * step(d2, 0.0) * taper * (0.25 + 1.3 * lines);
    float3 col = float3(1.0) * hot * 1.6
               + cA * (inC * (0.9 + 0.4 * n) + close * 0.95 + trail * 0.8)
               + cB * (close * 0.7 + trail * 0.5);
    col = 1.0 - exp(-col * 1.5);
    return float4(col * lv * ss(1.15, 0.95, abs(v.y) * 1.15) * ss(1.0, 0.85, abs(v.x)), 1.0);
}

// ---------------------------------------------------------------------------------------------------------------
// Un ciel de nuit sur toute l'image, la personne en est exclue.
// p.xy = d'où il s'ouvre (pixels), p.z = jusqu'où il s'est ouvert, p.w = largeur de son bord lumineux.

static float stars(float2 q, float dens, float tw, float t) {
    float2 i = floor(q), f = fract(q) - 0.5;
    float h = hash(i), h2 = hash(i + 17.3);
    float2 o = (float2(h2, fract(h2 * 31.7)) - 0.5) * 0.7;
    float d = length(f - o), b = max(h - dens, 0.0) / (1.0 - dens);
    float twk = 0.65 + 0.35 * sin(t * (1.5 + 6.0 * h2) * tw + h * 60.0);
    return b * b * exp(-d * d * 130.0) * twk * 3.2 + b * b * b * exp(-d * 16.0) * 0.14;
}

fragment float4 fxCosmos(FxV in [[stage_in]], constant FxU &u [[buffer(0)]], texture2d<float> m [[texture(0)]],
        texture2d<float> mw [[texture(1)]], sampler s [[sampler(0)]]) {
    float t = u.t, lv = u.lv; float3 cA = u.cA.rgb, cB = u.cB.rgb, cC = u.cC.rgb; float2 v = in.v; float2 uRes = u.uRes;
    float2 px = (v * 0.5 + 0.5) * uRes;
    float2 q = (px - uRes * 0.5) / min(uRes.x, uRes.y);
    float a = t * 0.014; float2 c = float2(0.0, -0.9);
    float2 qc = q - c;
    float2 qr = float2(cos(a) * qc.x + sin(a) * qc.y, -sin(a) * qc.x + cos(a) * qc.y) + c;
    float n1 = fbm(qr * 1.6 + float2(0.0, t * 0.012));
    float n2 = fbm(qr * 3.1 + float2(4.2, -t * 0.018) + n1 * 1.2);
    float band = exp(-pow((qr.y + qr.x * 0.55 + 0.05 + (n1 - 0.5) * 0.5) * 2.3, 2.0));
    float3 col = float3(0.01, 0.012, 0.04);
    col += cB * (pow(n1, 2.4) * 0.5 + band * n2 * 0.45);
    col += cA * (band * pow(n2, 2.2) * 0.8 + pow(n2, 4.0) * 0.3);
    col += cC * pow(max(n1 * n2 * 2.2 - 0.3, 0.0), 1.6) * 0.8;
    col += float3(0.1, 0.5, 1.0) * pow(max(n2 * (1.0 - n1) * 2.0 - 0.25, 0.0), 1.7) * 0.7;
    float st = stars(qr * 9.0, 0.8, 1.0, t) + stars(qr * 19.0 + 7.0, 0.74, 1.3, t) * 0.7 + stars(qr * 42.0 + 3.0, 0.62, 0.0, t) * 0.4 * (0.5 + 2.4 * band);
    col += float3(0.85, 0.92, 1.0) * st;
    for (int i = 0; i < 2; i++) {
        float k = float(i), T = t * 0.21 + k * 0.47, id = floor(T), tt = fract(T) * 3.4;
        float go = step(0.4, hash(float2(id, k + 1.0)));
        float2 o = float2(hash(float2(id, k + 3.0)) * 1.6 - 0.5, -0.6 + 0.45 * hash(float2(id, k + 5.0)));
        float2 dir = normalize(float2(-0.85 + 0.3 * k, 0.5));
        float2 rel = q - (o + dir * tt * 1.4);
        float al = dot(rel, dir), ac = abs(dot(rel, float2(-dir.y, dir.x)));
        float tail = ss(-0.42, 0.0, al) * step(al, 0.0);
        col += float3(0.9, 0.95, 1.0) * go * step(tt, 1.0) * sin(tt * 3.14159) * (tail * exp(-ac * 300.0) * 1.5 + exp(-dot(rel, rel) * 6000.0) * 2.2);
    }
    float2 b = bodyAt(in.position.xy, u, m, mw, s);
    return float4(scene(1.0 - exp(-col * 1.1), px, b, u) * lv, 1.0);
}

// Une plaine de roche fendue jusqu'à l'horizon, ses failles en feu, sous un ciel de fumée éclairée et un soleil énorme.
fragment float4 fxEmber(FxV in [[stage_in]], constant FxU &u [[buffer(0)]], texture2d<float> m [[texture(0)]],
        texture2d<float> mw [[texture(1)]], sampler s [[sampler(0)]]) {
    float t = u.t, lv = u.lv; float3 cA = u.cA.rgb, cB = u.cB.rgb; float2 v = in.v; float2 uRes = u.uRes;
    float2 px = (v * 0.5 + 0.5) * uRes;
    float2 q = (px - uRes * 0.5) / min(uRes.x, uRes.y);
    const float hz = 0.1;
    float3 col;
    if (q.y < hz) {
        float h = hz - q.y;
        float n = fbm(float2(q.x * 1.3 + t * 0.02, h * 2.4 - t * 0.05));
        float n2 = fbm(float2(q.x * 3.0 - t * 0.03, h * 5.0 - t * 0.09) + n * 1.5);
        float2 sc = q - float2(0.0, hz - 0.1); float sr = length(sc);
        float disc = ss(0.37, 0.35, sr);
        col = float3(0.03, 0.004, 0.006) + cB * (pow(n2, 2.0) * 0.6 * exp(-h * 1.5) + exp(-h * 5.0) * 0.45) + cA * pow(n2, 5.0) * 0.7 * exp(-h * 2.2);
        col += (cA * 0.8 + cB * 0.7) * exp(-max(sr - 0.35, 0.0) * 4.5) * 0.5;
        float3 sun = cB * (0.5 + 0.6 * fbm(sc * 6.0 + t * 0.05)) + cA * pow(fbm(sc * 9.0 - t * 0.08), 2.5) * 1.6 + float3(1.0, 0.85, 0.6) * pow(max(1.0 - sr / 0.36, 0.0), 2.0) * 0.5;
        col = mix(col, sun, disc * (1.0 - 0.7 * ss(0.3, 0.8, n2)));
    } else {
        float z = 0.2 / (q.y - hz + 0.003);
        float2 g = float2(q.x * z * 2.4, z * 2.2 + t * 0.12);
        float2 i = floor(g), f = fract(g); float m1 = 9.0, m2 = 9.0;
        for (int a = -1; a <= 1; a++) for (int bb = -1; bb <= 1; bb++) {
            float2 o = float2(float(a), float(bb));
            float2 c = o + float2(hash(i + o), hash(i + o + 31.0)) - f;
            float dd = dot(c, c);
            if (dd < m1) { m2 = m1; m1 = dd; } else if (dd < m2) { m2 = dd; }
        }
        float crack = sqrt(m2) - sqrt(m1);
        float fog = exp(-z * 0.2);
        float soft = exp(-crack * 9.0), hot = exp(-crack * 34.0);
        float pulse = 0.55 + 0.45 * sin(t * 1.2 + hash(i) * 20.0 + g.y * 0.7);
        float rock = fbm(g * 3.0) * 0.5;
        col = float3(0.035, 0.008, 0.006) * (0.4 + rock) + (cB * soft * 0.85 + cA * hot * 1.2 + float3(1.0, 0.9, 0.7) * hot * hot * 0.6) * pulse * fog;
        col = mix(cB * 0.55 + cA * 0.12, col, fog);
    }
    col += (cA * 0.55 + cB * 0.5) * exp(-abs(q.y - hz) * 20.0) * 0.75;
    for (int k = 0; k < 3; k++) {
        float kf = float(k), s2 = 6.0 + 5.0 * kf;
        float2 e = float2(q.x * s2 + sin(q.y * 3.0 + t * 0.7 + kf) * 0.5, q.y * s2 + t * (1.1 + 0.5 * kf));
        float2 ei = floor(e), ef = fract(e) - 0.5;
        float eh = hash(ei + kf * 7.0);
        float ed = length(ef - (float2(eh, fract(eh * 13.3)) - 0.5) * 0.6);
        col += mix(cA, float3(1.0, 0.9, 0.6), 0.5) * step(0.7, eh) * exp(-ed * ed * (120.0 + 80.0 * kf)) * (0.5 + 0.5 * sin(t * 5.0 + eh * 30.0)) * 1.6;
    }
    float2 b = bodyAt(in.position.xy, u, m, mw, s);
    return float4(scene(1.0 - exp(-col * 1.3), px, b, u) * lv, 1.0);
}

// L'eau profonde : des rais de lumière qui descendent de la surface, un filet de lumière qui ondule, des bulles.
fragment float4 fxAbyss(FxV in [[stage_in]], constant FxU &u [[buffer(0)]], texture2d<float> m [[texture(0)]],
        texture2d<float> mw [[texture(1)]], sampler s [[sampler(0)]]) {
    float t = u.t, lv = u.lv; float3 cA = u.cA.rgb, cB = u.cB.rgb; float2 v = in.v; float2 uRes = u.uRes;
    float2 px = (v * 0.5 + 0.5) * uRes;
    float2 q = (px - uRes * 0.5) / min(uRes.x, uRes.y);
    float depth = clamp(q.y + 0.5, 0.0, 1.2);
    float3 col = mix(cA * 0.22 + cB * 0.3, float3(0.0, 0.01, 0.04), ss(-0.1, 0.85, depth));
    float2 rd = q - float2(0.3, -1.7); float ang = atan2(rd.x, rd.y);
    float sh = fbm(float2(ang * 10.0 + t * 0.04, t * 0.1)) * 0.6 + fbm(float2(ang * 26.0 - t * 0.07, 3.0 + t * 0.17)) * 0.4;
    col += mix(cA, float3(1.0), 0.3) * pow(sh, 2.4) * exp(-depth * 1.25) * 4.2;
    float2 c = q * 4.5; float ca = 0.0;
    for (int i = 0; i < 3; i++) {
        float fi = float(i);
        c += float2(sin(c.y * 1.3 + t * 0.55 + fi), cos(c.x * 1.1 - t * 0.45 + fi * 2.0)) * 0.6;
        ca += 1.0 / (abs(sin(c.x) * cos(c.y)) * 10.0 + 0.32);
    }
    col += cA * ca * 0.04 * exp(-depth * 1.6);
    float n = fbm(q * 2.0 + float2(t * 0.03, -t * 0.02));
    col += cB * n * 0.3 * ss(0.1, 1.0, depth);
    for (int k = 0; k < 3; k++) {
        float kf = float(k), s2 = 5.0 + 4.5 * kf;
        float2 e = float2(q.x * s2 + sin(q.y * 4.0 + t * 0.9 + kf * 2.0) * 0.35, q.y * s2 + t * (0.7 + 0.35 * kf));
        float2 ei = floor(e), ef = fract(e) - 0.5;
        float eh = hash(ei + kf * 11.0);
        float2 off = ef - (float2(eh, fract(eh * 13.3)) - 0.5) * 0.6;
        float ed = length(off), br = 0.05 + 0.09 * fract(eh * 7.7);
        float bub = exp(-pow((ed - br) / 0.018, 2.0)) + exp(-pow(length(off + br * 0.45) / (br * 0.3), 2.0)) * 0.7;
        col += mix(cA, float3(1.0), 0.6) * step(0.8, eh) * bub * 0.75;
    }
    float2 pk = q * 26.0 + float2(sin(t * 0.3 + q.y * 5.0) * 0.4, t * 0.25);
    float2 pi = floor(pk); float ph = hash(pi + 3.7);
    float pd = length(fract(pk) - 0.5 - (float2(ph, fract(ph * 9.1)) - 0.5) * 0.7);
    col += mix(cA, float3(1.0), 0.5) * step(0.55, ph) * exp(-pd * pd * 160.0) * (0.6 + 0.4 * sin(t * 2.0 + ph * 40.0)) * 0.5 * exp(-depth * 0.8);
    float2 b = bodyAt(in.position.xy, u, m, mw, s);
    return float4(scene(1.0 - exp(-col * 1.5), px, b, u) * lv, 1.0);
}

// Un éclat en étoile, à longues traînées. p.x = finesse des traînées, p.y = quantité de centre blanc.
fragment float4 fxFlare(FxV in [[stage_in]], constant FxU &u [[buffer(0)]]) {
    float lv = u.lv; float4 p = u.p; float3 cA = u.cA.rgb; float2 v = in.v;
    float2 q = v; float r = length(q);
    float h = exp(-abs(q.y) * p.x) * exp(-abs(q.x) * 2.4);
    float w = exp(-abs(q.x) * p.x * 1.5) * exp(-abs(q.y) * 5.0) * 0.6;
    float2 d = float2(q.x + q.y, q.x - q.y) * 0.7071;
    float x = (exp(-abs(d.y) * p.x * 2.0) + exp(-abs(d.x) * p.x * 2.0)) * exp(-r * 7.0) * 0.5;
    float3 col = float3(1.0) * (exp(-r * r * 34.0) * 1.6 * p.y + h * 0.9 + w * 0.6 + x * 0.6) + cA * (h * 0.9 + w * 0.5 + exp(-r * 5.5) * 0.45 * p.y);
    return float4(col * lv * ss(1.0, 0.6, r), 1.0);
}

// ---------------------------------------------------------------------------------------------------------------
// Le voile d'un territoire : la pièce est noircie dans le cercle qui s'ouvre, partout sauf sur la personne.
// Rectangle plein écran. cA = la couleur du voile, lv = son opacité, p.xy = centre, p.z = rayon.
fragment float4 fxVeil(FxV in [[stage_in]], constant FxU &u [[buffer(0)]], texture2d<float> m [[texture(0)]],
        texture2d<float> mw [[texture(1)]], sampler s [[sampler(0)]]) {
    float2 px = (in.v * 0.5 + 0.5) * u.uRes;
    float d = length(px - u.p.xy);
    float inC = clamp(u.p.z - d + 0.5, 0.0, 1.0);
    float2 b = bodyAt(in.position.xy, u, m, mw, s);
    float a = inC * (1.0 - b.x) * (1.0 - b.x) * u.lv;
    return float4(u.cA.rgb * a, a);
}

// ===============================================================================================================
// Le dessin à plat : halos, disques, traits, anneaux, rectangles, triangles et images, posés sur l'image dans l'ordre.
// Tout sort en couleur prémultipliée ; « en lumière » veut dire qu'on ajoute sans rien masquer (alpha de sortie nul).

struct Frame2D {
    float2 res;     // taille de l'image, en pixels d'image
    float scale;    // la secousse : p' = p * scale + shift
    float px;       // pixels de la cible par pixel d'image (les calques sont plus petits que l'image)
    float2 shift;
    float2 pad;
};

struct Prim {
    float2 a;       // centre, ou départ d'un trait
    float2 b;       // demi-taille, ou arrivée d'un trait
    float4 color;   // couleur principale (non prémultipliée) et opacité
    float4 deep;    // seconde couleur (halos) ; pour un anneau : x = longueur du plein, y = du vide
    float4 q;       // x = genre, y = épaisseur, z = rotation, w = 1 en lumière
};

struct PrimV {
    float4 position [[position]];
    float2 local;               // position dans le repère de la forme, en pixels d'image
    float2 ext [[flat]];        // demi-taille, ou (demi-longueur, demi-épaisseur), ou (rayon, demi-épaisseur)
    float4 color [[flat]];
    float4 deep [[flat]];
    float4 q [[flat]];
};

static inline float4 toClip(float2 p, constant Frame2D &f) {
    float2 s = p * f.scale + f.shift;
    return float4(s.x / f.res.x * 2.0 - 1.0, 1.0 - s.y / f.res.y * 2.0, 0.0, 1.0);
}

#define K_RECT 0.0
#define K_GLOW 1.0
#define K_SHADE 2.0
#define K_LINE 4.0
#define K_RING 5.0
#define K_DOT 6.0

vertex PrimV primVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                        const device Prim *prims [[buffer(0)]], constant Frame2D &f [[buffer(1)]]) {
    const float2 corners[4] = { float2(-1, -1), float2(1, -1), float2(-1, 1), float2(1, 1) };
    Prim pr = prims[iid];
    float2 c = corners[vid];
    float margin = 1.0 / f.px;      // de quoi adoucir le bord
    PrimV o;
    o.color = pr.color; o.deep = pr.deep; o.q = pr.q;
    float kind = pr.q.x;
    float2 pos;
    if (kind == K_LINE) {
        // Un trait à bouts ronds : un rectangle le long du segment, élargi d'une demi-épaisseur.
        float2 d = pr.b - pr.a; float len = length(d);
        float2 ux = len > 1e-4 ? d / len : float2(1.0, 0.0), uy = float2(-ux.y, ux.x);
        float hw = pr.q.y * 0.5, hl = len * 0.5;
        o.local = c * float2(hl + hw + margin, hw + margin); o.ext = float2(hl, hw);
        pos = (pr.a + pr.b) * 0.5 + ux * o.local.x + uy * o.local.y;
    } else if (kind == K_RING) {
        o.local = c * (pr.b.x + pr.q.y * 0.5 + margin); o.ext = float2(pr.b.x, pr.q.y * 0.5);
        pos = pr.a + o.local;
    } else if (kind == K_RECT) {
        float cs = cos(pr.q.z), sn = sin(pr.q.z);
        o.local = c * (pr.b + margin); o.ext = pr.b;
        pos = pr.a + float2(o.local.x * cs - o.local.y * sn, o.local.x * sn + o.local.y * cs);
    } else if (kind == K_DOT) {
        o.local = c * (pr.b + margin); o.ext = pr.b;
        pos = pr.a + o.local;
    } else {
        o.local = c * pr.b; o.ext = pr.b;
        pos = pr.a + o.local;
    }
    o.position = toClip(pos, f);
    return o;
}

// Quelle part du pixel est couverte, à `d` pixels d'image à l'intérieur du bord (négatif : dehors).
static inline float cover(float d, float px) { return clamp(d * px + 0.5, 0.0, 1.0); }
// Pareil pour un trait de demi-épaisseur `hw` : plus fin qu'un pixel, il reste large d'un pixel mais pâlit d'autant.
static inline float coverLine(float dist, float hw, float px) {
    float h = hw * px;
    if (h < 0.5) return clamp(1.0 - dist * px, 0.0, 1.0) * (h * 2.0);
    return clamp((hw - dist) * px + 0.5, 0.0, 1.0);
}

fragment float4 primFragment(PrimV in [[stage_in]], constant Frame2D &f [[buffer(1)]]) {
    float kind = in.q.x;
    float3 rgb = in.color.rgb; float alpha = in.color.a; float cov = 1.0;
    if (kind == K_LINE) {
        float2 pp = in.local; pp.x = max(abs(pp.x) - in.ext.x, 0.0);
        cov = coverLine(length(pp), in.ext.y, f.px);
    } else if (kind == K_RING) {
        float r = length(in.local);
        cov = coverLine(abs(r - in.ext.x), in.ext.y, f.px);
        if (in.deep.x > 0.0) {
            // Pointillé : la position le long du cercle, en pixels.
            float along = (atan2(in.local.y, in.local.x) - in.q.z) * in.ext.x;
            float period = in.deep.x + in.deep.y;
            float ph = along - period * floor(along / period);
            cov *= cover(min(ph, in.deep.x - ph), f.px);
        }
    } else if (kind == K_RECT) {
        float2 d = in.ext - abs(in.local);
        cov = cover(min(d.x, d.y), f.px);
    } else if (kind == K_DOT) {
        cov = cover(in.ext.x - length(in.local), f.px);
    } else {
        // Un dégradé rond, du centre au bord.
        float r = length(in.local / in.ext);
        if (r >= 1.0) discard_fragment();
        float4 g;
        if (kind == K_GLOW) {
            float4 c0 = float4(in.color.rgb, 1.0), c1 = float4(in.color.rgb, 0.6), c2 = float4(in.deep.rgb, 0.16), c3 = float4(in.deep.rgb, 0.0);
            if (r < 0.22) g = mix(c0, c1, r / 0.22);
            else if (r < 0.55) g = mix(c1, c2, (r - 0.22) / 0.33);
            else g = mix(c2, c3, (r - 0.55) / 0.45);
        } else {
            float3 ink = float3(2.0, 3.0, 10.0) / 255.0;
            g = r < 0.5 ? mix(float4(ink, 1.0), float4(ink, 0.92), r / 0.5) : mix(float4(ink, 0.92), float4(ink, 0.0), (r - 0.5) / 0.5);
        }
        rgb = g.rgb; alpha *= g.a;
    }
    float a = alpha * cov;
    return float4(rgb * a, in.q.w > 0.5 ? 0.0 : a);
}

// Des triangles à bords adoucis : traits de vitesse, bandeau, plumes, lignes brisées.
struct TriIn {
    float2 pos;
    float2 k;       // y = genre : 0 triangle uni, 1 plume (x = position le long de la plume), 2 ligne brisée
    float4 color;
    float4 q;       // triangle, plume : x, y, z valent 0 sur les bords à adoucir ; ligne : x = écart à l'axe, y = demi-épaisseur
                    // w = 1 en lumière
};
struct TriV {
    float4 position [[position]];
    float4 color;
    float3 edge;
    float2 k;
    float light [[flat]];
};

vertex TriV triVertex(uint vid [[vertex_id]], const device TriIn *verts [[buffer(0)]], constant Frame2D &f [[buffer(1)]]) {
    TriIn t = verts[vid];
    TriV o;
    o.position = toClip(t.pos, f);
    o.color = t.color; o.edge = t.q.xyz; o.k = t.k; o.light = t.q.w;
    return o;
}

struct TriU { float4 main; float4 deep; };

fragment float4 triFragment(TriV in [[stage_in]], constant Frame2D &f [[buffer(1)]], constant TriU &u [[buffer(2)]]) {
    float3 rgb = in.color.rgb; float alpha = in.color.a; float cov;
    if (in.k.y > 1.5) {
        cov = coverLine(abs(in.edge.x), in.edge.y, f.px);
    } else {
        // Chaque coordonnée vaut 0 sur un bord ; sa pente d'un pixel à l'autre donne la largeur d'un pixel.
        float3 w = fwidth(in.edge);
        float3 e = clamp(in.edge / max(w, float3(1e-6)), 0.0, 1.0);
        cov = min(e.x, min(e.y, e.z));
        if (in.k.y > 0.5) {
            // Une plume : blanche à la base, de la couleur de l'énergie au milieu, sombre à la pointe.
            float k = clamp(in.k.x, 0.0, 1.0);
            float4 c0 = float4(1.0, 1.0, 1.0, 0.26), c1 = float4(u.main.rgb, 0.36), c2 = float4(u.deep.rgb, 0.07);
            float4 g = k < 0.4 ? mix(c0, c1, k / 0.4) : mix(c1, c2, (k - 0.4) / 0.6);
            rgb = g.rgb; alpha *= g.a;
        }
    }
    float a = alpha * cov;
    return float4(rgb * a, in.light > 0.5 ? 0.0 : a);
}

// Une image posée sur un quadrilatère : la prise de vue, un texte, le calque des effets, les ailes.
struct ImageU {
    float4 p0;      // les quatre coins, deux par vecteur : haut gauche, haut droit
    float4 p1;      // bas gauche, bas droit
    float4 uv0;     // les coordonnées de texture des mêmes coins (la silhouette se lit aux mêmes)
    float4 uv1;
    float4 tint;    // rgb multiplie l'image, a = opacité
    float4 mode;    // x : 1 en lumière ; y : 1 = ne garder que la silhouette, 2 = effacer la cible sous la silhouette ;
                    // z : niveau de réduction à lire ; w : 1 = image opaque (prise de vue)
};
struct ImageV {
    float4 position [[position]];
    float2 uv;
};

vertex ImageV imageVertex(uint vid [[vertex_id]], constant ImageU &u [[buffer(0)]], constant Frame2D &f [[buffer(1)]]) {
    float2 pts[4] = { u.p0.xy, u.p0.zw, u.p1.xy, u.p1.zw };
    float2 uvs[4] = { u.uv0.xy, u.uv0.zw, u.uv1.xy, u.uv1.zw };
    ImageV o;
    o.position = toClip(pts[vid], f);
    o.uv = uvs[vid];
    return o;
}

fragment float4 imageFragment(ImageV in [[stage_in]], constant ImageU &u [[buffer(0)]],
                              texture2d<float> tex [[texture(0)]], texture2d<float> mask [[texture(1)]],
                              sampler s [[sampler(0)]]) {
    float a = u.tint.a;
    if (u.mode.y > 1.5) {
        // Effacer deux fois de suite selon la silhouette : il reste (1 - m)² de ce qui était là.
        float mk = mask.sample(s, in.uv, level(0.0)).r;
        return float4(0.0, 0.0, 0.0, mk * (2.0 - mk) * a);
    }
    float4 c = tex.sample(s, in.uv, level(u.mode.z));
    if (u.mode.w > 0.5) c.a = 1.0;
    if (u.mode.y > 0.5) a *= mask.sample(s, in.uv, level(0.0)).r;
    return float4(c.rgb * u.tint.rgb * a, u.mode.x > 0.5 ? 0.0 : c.a * a);
}
