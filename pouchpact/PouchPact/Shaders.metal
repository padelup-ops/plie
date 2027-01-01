#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// POUCHPACT : le sachet en plastique et les pièces, calculés pixel par pixel. Repris d'Hélium (helium/Helium/Shaders.metal),
// avec une forme de plus : la pièce de monnaie (forme 6).
//
// `pouch` dessine le sachet et ce qui est posé dedans : le plastique est une hauteur (bord gonflé, bosse au-dessus de
// chaque pièce, froissures là où il est lâche), éclairée comme en studio. `pill` dessine une seule pièce en relief,
// tournée dans l'espace.
//
// Le bloc CORE s'écrit dans la partie commune à Metal et à GLSL : tools/apercu.mjs l'essaie dans un navigateur, sans Mac.

#define DATA , device const float *D, int count
#define PASS , D, count
#define TEX , texture2d<half> folds
#define PASSTEX , folds
#define FOLDS(uv) float4(folds.sample(sampler(filter::linear, address::repeat), uv))
#define S(a, b, x) smoothstep_any(a, b, x)

// smoothstep, y compris quand la première borne est la plus grande (le résultat s’inverse alors).
static float smoothstep_any(float a, float b, float x) {
    float k = clamp((x - a) / (b - a), 0.0, 1.0);
    return k * k * (3.0 - 2.0 * k);
}
//CORE-BEGIN
static float sat(float x) { return clamp(x, 0.0, 1.0); }

static float hash1(float2 q) {
    q = fract(q * float2(123.34, 456.21));
    q += dot(q, q + 45.32);
    return fract(q.x * q.y);
}

static float noise2(float2 q) {
    float2 i = floor(q);
    float2 f = fract(q);
    f = f * f * (3.0 - 2.0 * f);
    float a = mix(hash1(i), hash1(i + float2(1.0, 0.0)), f.x);
    float b = mix(hash1(i + float2(0.0, 1.0)), hash1(i + float2(1.0, 1.0)), f.x);
    return mix(a, b, f.y);
}

static float smin2(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

static float box2(float2 p, float2 b, float r) {
    float2 q = abs(p) - b + r;
    return min(max(q.x, q.y), 0.0) + length(max(q, float2(0.0, 0.0))) - r;
}

// ---------------------------------------------------------------- les pilules
// Formes : 0 rond, 1 long, 2 gélule, 3 capsule molle, 4 carré, 5 goutte, 6 pièce de monnaie, 7 billet.
// L : demi-axe, R : rayon (pour un billet : demi-longueur et demi-hauteur).

// Le contour vu de dessus : distance signée, puis direction de l'extérieur.
static float3 outline(float2 q, float kind, float L, float R) {
    if (kind > 6.5) {
        // Un billet : un rectangle aux coins à peine arrondis.
        float r = R * 0.09;
        float2 a = abs(q) - float2(L, R) + r;
        float2 m = max(a, float2(0.0, 0.0));
        float d = min(max(a.x, a.y), 0.0) + length(m) - r;
        float2 g = length(m) > 0.0001 ? normalize(m) : (a.x > a.y ? float2(1.0, 0.0) : float2(0.0, 1.0));
        return float3(d, g * float2(q.x < 0.0 ? -1.0 : 1.0, q.y < 0.0 ? -1.0 : 1.0));
    }
    if (kind > 3.5 && kind < 4.5) {
        float2 b = float2(R * 0.9, R * 0.9);
        float r = R * 0.36;
        float2 a = abs(q) - b + r;
        float2 m = max(a, float2(0.0, 0.0));
        float d = min(max(a.x, a.y), 0.0) + length(m) - r;
        float2 g = length(m) > 0.0001 ? normalize(m) : (a.x > a.y ? float2(1.0, 0.0) : float2(0.0, 1.0));
        return float3(d, g * float2(q.x < 0.0 ? -1.0 : 1.0, q.y < 0.0 ? -1.0 : 1.0));
    }
    if (kind > 4.5 && kind < 5.5) {
        // Une goutte : un gros rond et une pointe, vers le haut.
        float r2 = R * 0.16;
        float h = R * 1.45;
        float2 p = float2(abs(q.x), -(q.y - R * 0.42));
        float b = (R - r2) / h;
        float a = sqrt(1.0 - b * b);
        float k = dot(p, float2(-b, a));
        float2 v = p;
        float d = length(p) - R;
        if (k > a * h) { v = p - float2(0.0, h); d = length(v) - r2; }
        else if (k > 0.0) { v = float2(a, b); d = dot(p, v) - R; }
        v = v / max(length(v), 0.0001);
        return float3(d, v.x * (q.x < 0.0 ? -1.0 : 1.0), -v.y);
    }
    float2 v = q - float2(clamp(q.x, -L, L), 0.0);
    float l = max(length(v), 0.0001);
    return float3(l - R, v / l);
}

// Le « $ » frappé sur la pièce : distance signée, en rayons (négative dans le trait).
static float dollar(float2 q) {
    float2 p = float2(q.x, -q.y);
    float a = 0.185;
    float d = 1e5;
    // Les deux boucles du S se répondent par symétrie centrale : un arc de 240°, ramené autour de l'axe vertical.
    for (int i = 0; i < 2; i++) {
        float2 v = (i == 0 ? p : -p) - float2(0.0, a);
        float2 w = float2(abs(v.x * 0.5 + v.y * 0.8660254), -v.x * 0.8660254 + v.y * 0.5);
        float arc = (-0.5 * w.x > 0.8660254 * w.y) ? length(w - float2(0.8660254, -0.5) * a) : abs(length(w) - a);
        d = min(d, arc);
    }
    float bar = length(float2(p.x, max(abs(p.y) - 0.50, 0.0)));
    return min(d, bar) - 0.052;
}

// Un trait entre deux points, et un arc ouvert autour de l'axe des y (sc : sinus et cosinus de la demi-ouverture).
static float seg2(float2 p, float2 a, float2 b) {
    float2 pa = p - a;
    float2 ba = b - a;
    return length(pa - ba * sat(dot(pa, ba) / dot(ba, ba)));
}

static float arc2(float2 p, float2 sc, float ra) {
    p.x = abs(p.x);
    return sc.y * p.x > sc.x * p.y ? length(p - sc * ra) : abs(length(p) - ra);
}

// Un chiffre d'un billet (0, 1, 2 ou 5), haut d'une unité environ : distance à son trait.
static float digit(float2 p, float n) {
    if (n < 0.5) {
        float2 v = p - float2(0.0, clamp(p.y, -0.16, 0.16));
        return abs(length(v) - 0.25);
    }
    if (n < 1.5) return min(seg2(p, float2(0.05, -0.41), float2(0.05, 0.41)), seg2(p, float2(0.05, -0.41), float2(-0.15, -0.25)));
    if (n < 3.5) {
        float2 v = p - float2(0.0, -0.17);
        float top = arc2(float2(v.x * 0.940 + v.y * 0.342, v.x * 0.342 - v.y * 0.940), float2(0.940, -0.342), 0.24);
        return min(top, min(seg2(p, float2(0.184, -0.016), float2(-0.24, 0.41)), seg2(p, float2(-0.24, 0.41), float2(0.26, 0.41))));
    }
    float2 v = p - float2(-0.02, 0.15);
    float bowl = arc2(float2(v.y, v.x), float2(0.643, -0.766), 0.26);
    return min(bowl, min(seg2(p, float2(-0.17, -0.41), float2(0.22, -0.41)), seg2(p, float2(-0.17, -0.41), float2(-0.215, -0.02))));
}

// La valeur d'un billet (1, 5, 10, 20, 50 ou 100), centrée : distance au trait, et en y sa demi-largeur.
static float2 numeral(float2 p, float value) {
    if (value < 7.5) return float2(digit(p, value), 0.30);
    if (value < 75.0) {
        float tens = floor(value / 10.0 + 0.01);
        return float2(min(digit(p + float2(0.33, 0.0), tens), digit(p - float2(0.33, 0.0), value - 10.0 * tens)), 0.63);
    }
    return float2(min(digit(p + float2(0.68, 0.0), 1.0), min(digit(p + float2(0.03, 0.0), 0.0), digit(p - float2(0.63, 0.0), 0.0))), 0.95);
}

// Un billet : papier vert pâle, encre vert sombre. Un cadre, un médaillon frappé d'un « $ », la valeur aux quatre coins,
// de fines ondes comme une gravure. Un billet stylisé : ni portrait, ni sceau, ni texte d'un vrai billet.
// q : position sur le billet, en demi-hauteurs ; Lr : sa demi-longueur ; value : ce qu'il vaut.
static float3 billLight(float3 n, float2 q, float Lr, float3 base, float value, float nl) {
    float3 paper = mix(base, float3(0.985, 1.0, 0.955), 0.66);
    float3 ink = base * base * float3(0.50, 0.66, 0.62);
    float3 col = paper;
    // Le champ gravé, dans le cadre.
    float frame = box2(q, float2(Lr - 0.13, 0.87), 0.07);
    float panel = box2(q, float2(Lr - 0.25, 0.75), 0.05);
    float3 field = mix(paper, base, 0.50);
    col = mix(col, field, S(0.02, -0.02, panel));
    float wave = sin(q.y * 30.0 + 2.4 * sin(q.x * 5.5)) * 0.5 + 0.5;
    col = mix(col, mix(field, ink, 0.30), S(0.55, 0.95, wave) * S(0.0, -0.06, panel) * 0.55);
    col = mix(col, ink, S(0.030, 0.008, abs(frame)) * 0.85);
    col = mix(col, ink, S(0.020, 0.004, abs(panel)) * 0.55);
    // Deux rosaces, de part et d'autre.
    float2 side = float2(abs(q.x) - Lr * 0.445, q.y);
    float rose = length(side);
    col = mix(col, paper, S(0.26, 0.23, rose) * 0.75);
    col = mix(col, ink, S(0.026, 0.006, abs(rose - 0.24)) * 0.75);
    col = mix(col, ink, S(0.022, 0.004, abs(rose - 0.155 - 0.02 * sin(atan2(side.y, side.x) * 12.0))) * 0.50);
    col = mix(col, mix(base, ink, 0.45), S(0.085, 0.065, rose));
    // Le médaillon et son « $ ».
    float oval = (length(q / float2(0.60, 0.76)) - 1.0) * 0.60;
    col = mix(col, mix(base, ink, 0.42), S(0.015, -0.015, oval));
    col = mix(col, ink, S(0.040, 0.012, abs(oval)) * 0.9);
    col = mix(col, paper, S(0.030, 0.008, abs(oval + 0.075)) * 0.55);
    col = mix(col, paper, S(0.020, -0.020, dollar(q * 1.12) / 1.12) * S(0.0, -0.05, oval));
    // La valeur, dans chaque coin.
    float k = value > 75.0 ? 0.35 : 0.42;
    float2 num0 = numeral(float2(0.0, 0.0), value);
    float2 corner = float2(Lr - 0.40 - num0.y * k, 0.44);
    float2 pn = (q - float2(q.x < 0.0 ? -corner.x : corner.x, q.y < 0.0 ? -corner.y : corner.y)) / k;
    float dn = numeral(pn, value).x * k;
    float plate = box2(pn * k, float2(num0.y * k + 0.10, 0.27), 0.10);
    col = mix(col, paper, S(0.02, -0.02, plate) * 0.88);
    col = mix(col, ink, S(0.050, 0.022, dn));
    // Le papier sous la lumière : un rien de satin, la tranche plus sombre.
    col *= 0.95 + 0.07 * S(0.1, 0.9, nl);
    float edge = box2(q, float2(Lr, 1.0), 0.09);
    col = mix(col, ink, S(-0.045, 0.0, edge) * 0.30);
    return min(col, float3(1.0, 1.0, 1.0));
}

// Une pièce de monnaie : métal satiné. Deux reflets en éventail qui tournent avec la lumière, un listel en relief
// près du bord, le « $ » frappé au milieu, la tranche dans l'ombre en bas. q : position sur la pièce, en rayons,
// dans le repère de la pièce ; n : la normale vue de face ; nl : la lumière reçue.
static float strike(float2 q, float value) {
    if (value < 0.5) return dollar(q);
    float k = value > 7.5 ? 0.74 : 0.98;
    return (numeral(q / k, value).x - 0.082) * k;
}

static float3 coinLight(float3 n, float2 q, float3 base, float nl, float value) {
    float r = length(q);
    float white = min(base.r, min(base.g, base.b));
    float3 deep = mix(base * base * float3(0.84, 0.74, 0.66), base * 0.70, white);
    float3 pale = mix(base, float3(1.0, 1.0, 0.97), 0.62);
    float2 sun = float2(-0.54, -0.84);
    // La pente, même infime, dit de quel côté du centre on se trouve à l'écran.
    float m = length(n.xy);
    float2 uv = n.xy / max(m, 0.00001);
    float2 ul = q / max(r, 0.0001);
    // Les reflets en éventail.
    float fan = 0.5 + 0.5 * (2.0 * (uv.x * 0.5817 + uv.y * 0.8134) * (uv.x * 0.5817 + uv.y * 0.8134) - 1.0);
    fan = fan * fan * (3.0 - 2.0 * fan);
    float sheen = fan * S(0.004, 0.045, m) * S(0.98, 0.60, m);
    float3 col = mix(deep, base, 0.58 + 0.42 * S(-0.15, 0.85, nl));
    col = mix(col, pale, sheen * 0.58);
    // Le listel : un anneau en relief, clair du côté de la lumière, sombre à l'opposé.
    float lit = dot(uv, sun) * S(0.004, 0.03, m);
    float ring = S(0.048, 0.014, abs(r - 0.80));
    col = mix(col, mix(deep * 0.86, pale, S(-0.35, 0.35, lit)), ring * (0.20 + 0.50 * abs(lit)));
    float dip = S(0.040, 0.010, abs(r - 0.712));
    col = mix(col, mix(pale, deep * 0.90, S(-0.35, 0.35, lit)), dip * 0.22 * abs(lit));
    // Le « $ » : la lumière de l'écran, ramenée dans le repère de la pièce.
    if (r < 0.66) {
        float c = r > 0.03 && m > 0.003 ? dot(ul, uv) : 1.0;
        float s = r > 0.03 && m > 0.003 ? ul.x * uv.y - ul.y * uv.x : 0.0;
        float2 to = float2(c * sun.x + s * sun.y, -s * sun.x + c * sun.y) * 0.030;
        float h = S(0.022, -0.022, strike(q, value));
        float emb = S(0.022, -0.022, strike(q - to, value)) - S(0.022, -0.022, strike(q + to, value));
        col = mix(col, pale, 0.10 * h + 0.62 * max(emb, 0.0));
        col = mix(col, deep * 0.82, 0.55 * max(-emb, 0.0));
    }
    // La tranche, du côté opposé à la lumière.
    float under = S(0.25, 1.0, n.y * 0.9 + n.x * 0.35);
    col = mix(col, deep * 0.80, under * 0.72);
    col += 0.05 * pow(sat(nl), 6.0);
    return min(col, float3(1.0, 1.0, 1.0));
}

// L'éclairage d'une pilule. n : normale vue de face (z vers l'œil) ; q : position sur la pilule, en rayons.
static float3 pillLight(float3 n, float2 q, float kind, float Lr, float3 c1, float3 c2, float face) {
    float3 key = normalize(float3(-0.46, -0.72, 0.80));
    float nl = dot(n, key);
    if (kind > 6.5) return billLight(n, q, Lr, c1, c2.x, nl);
    if (kind > 5.5) return coinLight(n, q, c1, nl, c2.x);
    float3 base = c1;
    float gloss = 0.0;
    float seam = 0.0;
    if (kind > 1.5 && kind < 2.5) {
        base = q.x < 0.0 ? c1 : c2;
        seam = exp(-abs(q.x - 0.03) * 46.0) * 0.16;
        gloss = 1.0;
    }
    if (kind > 2.5 && kind < 3.5) gloss = 1.0;
    if (kind > 4.5 && kind < 5.5) gloss = 1.0;
    float white = min(base.r, min(base.g, base.b));
    float3 deep = mix(base * base * float3(0.92, 0.86, 0.86), base * 0.80, white);
    float light = 0.5 + 0.5 * nl;
    float3 col;
    if (kind > 2.5 && gloss > 0.5) {
        // Matière translucide : sombre du côté de la lumière, elle ressort en bas à droite.
        float2 along = normalize(float2(0.42, 0.86));
        float thru = sat(dot(n.xy, along) * 0.50 + dot(q, along) * 0.36 + 0.02);
        float3 amber = mix(base, base * base, 0.24) * float3(0.965, 0.98, 1.0);
        float3 glow = min(base * 1.12 + float3(0.10, 0.17, 0.0) * (1.0 - white), float3(1.0, 1.0, 1.0));
        col = mix(amber, base, S(0.0, 0.45, thru));
        col = mix(col, glow, S(0.40, 1.02, thru));
        col *= 0.90 + 0.12 * S(0.1, 0.8, n.z);
        col += 0.05 * S(0.55, 1.0, nl);
    } else {
        col = mix(deep, base, S(0.30, 0.86, light));
        col *= 0.93 + 0.085 * S(0.45, 1.0, light);
        // Le bord du bas tourne dans l'ombre.
        float under = S(0.25, 1.0, n.y * 0.9 + n.x * 0.35);
        col = mix(col, deep * mix(0.90, 0.86, white), under * 0.75);
    }
    col *= 1.0 - seam;
    if (gloss > 0.5) {
        // Les fenêtres du studio : un carreau et une lame en haut à gauche, un filet à droite.
        float2 r = n.xy;
        float2 w = r - float2(-0.33, -0.52);
        w = float2(w.x * 0.93 + w.y * 0.36, -w.x * 0.36 + w.y * 0.93);
        float pane = S(0.105, 0.085, max(abs(w.x), abs(w.y) * 0.92));
        float2 u = r - float2(-0.62, -0.44);
        u = float2(u.x * 0.62 + u.y * 0.78, -u.x * 0.78 + u.y * 0.62);
        float blade = S(0.05, 0.035, abs(u.x)) * S(0.30, 0.26, abs(u.y));
        float line = S(0.030, 0.012, abs(r.x * 0.80 - r.y * 0.16 - 0.585)) * S(0.62, 0.2, abs(r.y + 0.1));
        float soft = S(0.62, 1.0, nl) * 0.10;
        col = mix(col, float3(1.0, 1.0, 0.985), sat(pane * 0.86 + blade * 0.62 + line * 0.34 + soft));
    } else {
        col += 0.045 * pow(sat(nl), 6.0);
    }
    return min(col, float3(1.0, 1.0, 1.0));
}

// Le trait de sécabilité : creux clair d'un côté, sombre de l'autre. Rend (éclairage, présence).
static float2 groove(float2 q, float kind, float Lr) {
    float2 a = kind > 0.5 && kind < 1.5 ? float2(q.y, q.x) : q;
    float len = kind > 0.5 && kind < 1.5 ? 0.50 : 0.62;
    if (kind > 1.5 && kind < 3.5) return float2(0.0, 0.0);
    if (kind > 4.5) return float2(0.0, 0.0);
    float along = S(len + 0.07, len, abs(a.x));
    float e = a.y / 0.042;
    float inside = S(1.35, 0.9, abs(e)) * along;
    return float2(-e * inside, inside);
}

// Relief d'une pilule posée à plat : normale et hauteur (en rayons) au point q (en rayons), à partir du contour.
static float4 flatPill(float2 q, float3 o, float kind) {
    float d = max(-o.x, 0.0);
    if (kind > 1.5 && (kind < 3.5 || (kind > 4.5 && kind < 5.5))) {
        float t = sat(1.0 - d);
        float z = sqrt(max(1.0 - t * t, 0.0));
        return float4(o.yz * t, z, z);
    }
    float b = kind > 6.5 ? 0.035 : kind > 5.5 ? 0.11 : 0.20;
    float t = sat(1.0 - d / b);
    float z = sqrt(max(1.0 - t * t, 0.0));
    float2 dome = q * (kind > 6.5 ? 0.02 : 0.10);
    float3 n = normalize(float3(o.yz * t + dome * (1.0 - t), max(z, 0.02)));
    return float4(n, 0.30 + b * z + 0.05 * (1.0 - dot(q, q)));
}

// ---------------------------------------------------------------- le sachet
// B : cadre du corps (x, y, largeur, hauteur) ; pocket : la poche du bas (0 à 1) ; cols, gap : les petits sachets.

// pull : de combien le doigt étire la poche.
static float bag(float2 p, float4 B, float pocket, float cols, float gap, float r, float2 pull) {
    float d;
    if (cols < 1.5) {
        // Un porte-monnaie : plus étroit en haut, où passe la fermeture éclair, il s'évase vers un fond bien rond.
        float2 c = B.xy + B.zw * 0.5;
        float k = mix(0.80, 1.0, S(0.0, 0.62, (p.y - B.y) / B.w));
        d = box2(float2((p.x - c.x) / k, p.y - c.y), B.zw * 0.5, p.y > c.y ? min(B.z, B.w) * 0.0118 * r : r * 0.8) * k;
    } else {
        // Des colonnes qui se touchent (gap négatif) puis se séparent.
        float w = (B.z - gap * (cols - 1.0)) / cols;
        float i = clamp(floor((p.x - B.x + gap * 0.5) / (w + gap)), 0.0, cols - 1.0);
        float2 c = float2(B.x + w * 0.5 + i * (w + gap), B.y + B.w * 0.5);
        d = box2(p - c, float2(w, B.w) * 0.5, r);
        float side = p.x < c.x ? -1.0 : 1.0;
        float j = clamp(i + side, 0.0, cols - 1.0);
        float2 c2 = float2(B.x + w * 0.5 + j * (w + gap), c.y);
        d = smin2(d, box2(p - c2, float2(w, B.w) * 0.5, r), max(1.0, 14.0 - max(gap, 0.0) * 1.6));
    }
    if (pocket > 0.001) {
        float R = B.z * 0.240 * (0.3 + 0.7 * pocket);
        float2 c = float2(B.x + B.z * 0.5, B.y + B.w - R + R * 1.07 * pocket);
        c.y += min(pull.y, 0.0) * 0.6;
        // Tirée, elle s'allonge et s'affine un peu.
        float2 v = p - c;
        float m = dot(pull, pull);
        float along = m > 0.01 ? clamp(dot(v, pull) / m, 0.0, 1.0) : 0.0;
        d = smin2(d, length(v - pull * along) - R * (1.0 - 0.0011 * sqrt(m) * along), 44.0 * pocket + 1.0);
    }
    return d;
}

// Les lumières du studio, vues dans le plastique : s est la pente. Rend (blanc ajouté, gris ajouté).
static float2 studio(float2 s) {
    float m = length(s);
    float white = 0.0;
    // Grande boîte à lumière en haut à gauche, aux bords francs.
    float2 a = float2(s.x * 0.86 + s.y * 0.50, -s.x * 0.50 + s.y * 0.86);
    white += S(0.05, 0.0, abs(a.x + 0.84) - 0.20) * S(0.06, 0.0, abs(a.y + 0.10) - 0.42);
    // Deux lampes en bande : des filets le long des arêtes.
    white += 0.85 * S(0.045, 0.015, abs(s.x - 0.58)) * S(0.75, 0.35, abs(s.y));
    white += 0.70 * S(0.040, 0.012, abs(s.x + 0.46)) * S(0.55, 0.2, abs(s.y));
    white += 0.55 * S(0.045, 0.012, abs(s.y - 0.70)) * S(0.6, 0.2, abs(s.x));
    float gray = 0.066 * S(0.18, 1.0, m) + 0.032 * S(0.05, 0.7, s.y) + 0.016 * S(0.02, 0.3, m);
    return float2(sat(white), gray);
}

// La fermeture éclair du porte-monnaie : un ruban, deux rangées de dents, un curseur et sa tirette.
// open : 0 fermée (le curseur à droite), 1 ouverte (le curseur a glissé vers la gauche, les dents s'écartent derrière lui).
// Rend la couleur et ce qu'elle couvre.
static float3 steel(float lit) {
    return mix(float3(0.60, 0.61, 0.63), float3(0.99, 0.99, 1.0), sat(lit));
}

static float4 zipper(float2 p, float4 B, float open, float px) {
    float yz = B.y + 27.0;
    float v = p.y - yz;
    if (v < -30.0 || v > 64.0) return float4(0.0, 0.0, 0.0, 0.0);
    float x0 = B.x + B.z * 0.094 + 18.0;
    float x1 = B.x + B.z * 0.906 - 18.0;
    float stopL = x0 + 9.0;
    float stopR = x1 - 9.0;
    float xs = mix(stopR - 10.0, stopL + (stopR - stopL) * 0.26, open);
    // L'écart entre les deux rangées : une lentille, du curseur à la butée.
    float from = xs + 6.0;
    float t = sat((p.x - from) / max(stopR - 3.0 - from, 1.0));
    float bow = sin(3.14159265 * t);
    float h = 12.5 * S(0.0, 0.55, open) * sqrt(max(bow, 0.0)) * (p.x > from && p.x < stopR - 3.0 ? 1.0 : 0.0);
    float sa = -v - h;                   // au-dessus du bord haut de l'ouverture
    float sb = v - h;                    // au-dessous du bord bas

    float3 col = float3(0.0, 0.0, 0.0);
    float a = 0.0;

    // Le ruban : il se bombe un peu là où la fermeture bâille.
    float hw = 12.0 + 0.5 * h;
    float band = max(abs(v) - hw, max(x0 - p.x, p.x - x1));
    float tape = S(px, -px, band);
    float weave = 0.5 + 0.5 * sin((p.x + v * 0.6) * 2.4);
    float3 ribbon = float3(0.925, 0.925, 0.93) + 0.012 * (weave - 0.5);
    // Plus clair en haut de chaque moitié, une ombre le long des dents.
    ribbon *= 1.0 - 0.05 * S(7.0, 2.0, min(abs(sa), abs(sb)));
    // La couture, en pointillé.
    float seam = S(0.9, 0.2, abs(abs(v) - hw + 3.2)) * step(fract(p.x / 5.4), 0.62);
    ribbon = mix(ribbon, float3(0.80, 0.80, 0.81), seam * 0.8);
    ribbon = mix(ribbon, float3(0.78, 0.78, 0.79), S(1.2, 0.0, abs(band)) * 0.55);
    // L'ombre du ruban sur le plastique.
    col = float3(0.0, 0.0, 0.0);
    a = 0.10 * S(5.0, 0.0, band) * (1.0 - tape);
    col = mix(col, ribbon, tape);
    a = max(a, tape);

    // L'ouverture : on voit l'intérieur, plus sombre sous le bord du haut.
    float gap = S(0.6, -0.6, max(sa, sb)) * tape;
    float3 inside = mix(float3(0.74, 0.74, 0.76), float3(0.915, 0.915, 0.92), S(-h, h * 0.7, v));
    col = mix(col, inside, gap);

    // Les dents : deux rangées décalées d'un demi-pas, qui s'emboîtent quand la fermeture est close.
    float pitch = 5.0;
    float ca = (fract(p.x / pitch) - 0.5) * pitch;
    float cb = (fract(p.x / pitch + 0.5) - 0.5) * pitch;
    float da = box2(float2(ca, sa - 1.75), float2(1.25, 3.45), 1.0);
    float db = box2(float2(cb, sb - 1.75), float2(1.25, 3.45), 1.0);
    float dt = min(da, db);
    float cx = da < db ? ca : cb;
    float run = S(0.0, 1.0, p.x - stopL) * S(0.0, 1.0, stopR - p.x);
    float tooth = S(px, -px, dt) * run;
    float3 metal = steel(0.62 - 0.30 * cx - 0.045 * v) * (1.0 - 0.22 * S(-1.1, 0.0, dt));
    col = mix(col, float3(0.0, 0.0, 0.0), 0.16 * S(2.0, 0.0, dt - 0.6) * run * (1.0 - tooth) * (1.0 - gap));
    col = mix(col, metal, tooth);

    // Les deux butées.
    float ds = min(box2(p - float2(stopL - 2.0, yz), float2(2.1, 5.6), 1.4), box2(p - float2(stopR + 2.0, yz), float2(2.1, 5.6), 1.4));
    col = mix(col, steel(0.70 - 0.10 * v) * (1.0 - 0.22 * S(-1.1, 0.0, ds)), S(px, -px, ds));

    // La tirette pend sous le curseur, au bout d'un anneau ; son ombre sur le plastique.
    float2 pt = p - float2(xs, yz + 31.0);
    float tab = box2(pt, float2(6.6, 15.5), 6.6);
    float slot = box2(pt - float2(0.0, 6.0), float2(2.3, 4.6), 2.3);
    float dtab = max(tab, -slot);
    float link = abs(length(p - float2(xs, yz + 13.0)) - 4.6) - 1.25;
    float hang = min(dtab, link);
    float shade = 0.19 * S(7.0, 0.0, max(min(box2(pt - float2(1.6, 3.4), float2(6.6, 15.5), 6.6), length(p - float2(xs + 1.6, yz + 16.4)) - 5.8), 0.0));
    col = mix(col, float3(0.0, 0.0, 0.0), shade * a);
    a = max(a, shade);
    float3 tabc = steel(0.70 - 0.11 * pt.x + 0.18 * S(1.5, 0.0, abs(pt.x + 2.6)) - 0.006 * pt.y) * (1.0 - 0.25 * S(-1.3, 0.0, hang));
    float ontab = S(px, -px, hang);
    col = mix(col, tabc, ontab);
    a = max(a, ontab);

    // Le curseur : un corps poli, un pontet.
    float2 pc = p - float2(xs, yz);
    float body = box2(pc, float2(7.6, 10.6), 4.2);
    float sh2 = 0.22 * S(6.0, 0.0, max(box2(pc - float2(1.0, 3.0), float2(7.6, 10.6), 4.2), 0.0));
    col = mix(col, float3(0.0, 0.0, 0.0), sh2 * a);
    a = max(a, sh2);
    float3 bc = steel(0.66 - 0.034 * pc.y + 0.22 * S(1.4, 0.0, abs(pc.x + 3.4))) * (1.0 - 0.28 * S(-1.4, 0.0, body));
    float onb = S(px, -px, body);
    col = mix(col, bc, onb);
    a = max(a, onb);
    float bridge = box2(pc + float2(1.5, 0.0), float2(3.4, 5.2), 2.2);
    float3 brc = steel(0.86 - 0.06 * pc.y) * (1.0 - 0.30 * S(-1.2, 0.0, bridge));
    col = mix(col, brc, S(px, -px, bridge));
    return float4(col, a);
}

// Tout le sachet. mode 0 : plastique et pilules ; 1 : seulement les reflets, à poser par-dessus les billes.
// T : le trou du film (x, y, ouverture de 0 à 1, rayon) ; pull : l'étirement de la poche (x, y) et la secousse quand le film cède.
static float4 pouchColor(float2 p, float px, float4 B, float4 shape, float4 T, float4 pull, float mode, float seal, float time DATA TEX) {
    float pocket = shape.x;
    float cols = shape.y;
    float gap = shape.z;
    float corner = shape.w;
    float d = bag(p, B, pocket, cols, gap, corner, pull.xy);
    float e = 0.75;
    float2 g = float2(bag(p + float2(e, 0.0), B, pocket, cols, gap, corner, pull.xy) - bag(p - float2(e, 0.0), B, pocket, cols, gap, corner, pull.xy),
                      bag(p + float2(0.0, e), B, pocket, cols, gap, corner, pull.xy) - bag(p - float2(0.0, e), B, pocket, cols, gap, corner, pull.xy)) / (2.0 * e);
    float small = mix(0.62, 1.0, seal);

    // Ombre portée du sachet sur la page.
    if (d > 0.0) {
        float2 off = p - float2(0.0, 9.0 * small);
        float ds = bag(off, B, pocket, cols, gap, corner, pull.xy);
        float sh = 0.075 * exp(-max(ds, 0.0) / (11.0 * small)) * S(-2.0, 3.0, d + 1.0);
        float edge = S(px, 0.0, d) * 0.10;
        float a = max(sh, edge);
        return mode > 0.5 ? float4(0.0, 0.0, 0.0, 0.0) : float4(0.0, 0.0, 0.0, a);
    }
    float D0 = -d;
    float rim = 9.0 * small;                       // le galon cousu, tout autour
    float inner = max(D0 - rim, 0.0);

    // Pente du plastique : le bord gonfle…
    float puff = mix(8.5, 21.0, seal);
    float2 slope = g * 0.96 * S(puff * 1.95, puff * 0.10, inner) * S(0.0, 1.5, inner);
    // … puis chaque pilule fait une bosse. On garde la plus haute, en douceur.
    float3 under = float3(0.955, 0.955, 0.957);
    float3 tint = float3(0.0, 0.0, 0.0);
    float tintW = 0.0;
    float cover = 0.0;
    float shadow = 0.0;
    float tight = 0.0;
    float2 push = float2(0.0, 0.0);
    float2 pucker = float2(0.0, 0.0);
    float total = 0.0;
    float top = -1.0;
    int n = count / 16;
    for (int i = 0; i < n; i++) {
        int k = i * 16;
        float s = D[k + 4];
        if (s < 0.01) continue;
        float R = D[k + 7] * s;
        float L = D[k + 6] * s;
        float2 v = p - float2(D[k], D[k + 1]);
        float reach = L + R + 46.0;
        if (dot(v, v) > reach * reach) continue;
        float ca = D[k + 2];
        float sa = D[k + 3];
        float2 q = float2(v.x * ca + v.y * sa, -v.x * sa + v.y * ca);
        float kind = D[k + 5];
        float3 o = outline(q, kind, L, R);
        if (kind > 6.5 && o.x > 16.0) continue;
        float2 og = float2(o.y * ca - o.z * sa, o.y * sa + o.z * ca);
        float wrap = D[k + 14];
        // La bosse : pente raide au bord de la pilule, puis le plastique retombe.
        float out1 = max(o.x, 0.0);
        float w = 21.0 + R * 0.14;
        float fall = exp(-out1 / (w * 0.62));
        float h = wrap * (R * 0.75) * (o.x > 0.0 ? fall : 1.0 + 0.10 * sat(-o.x / R));
        float weight = exp(h * 0.16) - 1.0;
        float steep = o.x > 0.0 ? 0.66 * S(w * 1.45, w * 0.55, o.x) + 0.30 * exp(-o.x / 5.0)
                                : 0.62 * exp(o.x / (R * 0.16)) + 0.22 * sat(1.0 + o.x / R);
        push += og * steep * wrap * weight;
        total += weight;
        tight = max(tight, wrap * S(30.0, 2.0, o.x));
        // Sous le doigt, le film se tend : des plis serrés, en rayons autour de la pilule.
        float tense = D[k + 15];
        if (tense > 0.002) {
            float2 foot = q - o.yz * o.x;
            float ridge = (noise2(foot / 5.2 + float2(31.0, 11.0)) - 0.5) * 1.7 + (noise2(foot / 2.7 + float2(7.0, 23.0)) - 0.5) * 0.8;
            float near = o.x < 0.0 ? S(-R * 0.34, -R * 0.04, o.x) : exp(-o.x / (R * 0.30));
            pucker += float2(-og.y, og.x) * ridge * near * tense * 2.3;
        }
        // Ombre de contact et reflet coloré sur le fond.
        float3 osh = outline(q - float2(3.0 * ca + 5.0 * sa, -3.0 * sa + 5.0 * ca) * 0.8, kind, L, R);
        shadow = max(shadow, 0.20 * exp(-max(osh.x, 0.0) / 7.0));
        float3 c1 = float3(D[k + 8], D[k + 9], D[k + 10]);
        float3 c2 = float3(D[k + 11], D[k + 12], D[k + 13]);
        float tw = exp(-out1 / 12.0) * (kind > 2.5 && kind < 5.5 ? 1.0 : 0.45);
        tint += (kind > 1.5 && kind < 2.5 && q.x > 0.0 ? c2 : c1) * tw;
        tintW += tw;
        if (o.x < px) {
            float2 qr = q / R;
            float4 f = flatPill(qr, float3(o.x / R, o.y, o.z), kind);
            float z = f.w * R;
            if (kind > 6.5) z = 0.2 + 3.0 * D[k + 12];
            if (z > top || cover < 0.5) {
                float2 gr = groove(qr, kind, L / R);
                float3 nl = f.xyz;
                if (kind > 0.5 && kind < 1.5) nl.x += gr.x * 0.62; else nl.y += gr.x * 0.62;
                nl = normalize(nl);
                float3 nv = float3(nl.x * ca - nl.y * sa, nl.x * sa + nl.y * ca, nl.z);
                float2 qv = float2(qr.x, qr.y);
                if (kind > 2.5 && kind < 5.5) qv = v / R;
                float3 c = pillLight(nv, qv, kind, L / R, c1, c2, 1.0) * (1.0 - 0.035 * gr.y);
                float a = S(px, -px, o.x);
                under = mix(under * (1.0 - shadow * (1.0 - cover)), c, a);
                cover = max(cover, a);
                top = z;
            }
        }
    }
    if (total > 0.0) {
        push /= total + 0.35;
        slope = mix(slope, push, sat(total * 0.9) * S(0.0, 14.0, inner));
    }

    // Les froissures : fortes dans la poche vide et en bas, faibles au milieu ; une pilule tend le plastique.
    float2 bottom = float2(B.x + B.z * 0.5, B.y + B.w);
    float low = S(118.0, 20.0, bottom.y - p.y) * pocket;
    float lip = S(44.0, 6.0, p.y - B.y) * (1.0 - S(0.0, 0.9, pocket));
    float knots = S(0.56, 0.74, noise2(float2(p.y / 46.0, p.x < B.x + B.z * 0.5 ? 3.0 : 17.0)));
    float sides = S(46.0, 14.0, inner) * (0.07 + 0.34 * knots) * S(B.y + B.w, B.y + B.w * 0.45, p.y);
    float corners = S(64.0, 10.0, length(float2(min(p.x - B.x, B.x + B.z - p.x), p.y - B.y))) * 0.9;
    float slack = max(max(low * 0.95, lip * 0.9), max(sides * small, corners * 0.8));
    slack *= 1.0 - 0.93 * tight;
    slack = max(slack, 0.030);
    // L'image des plis se répète sans couture. Elle est étirée en largeur : les plis du bas tombent en travers.
    float2 fp = p - float2(B.x + B.z * 0.5, B.y + B.w);
    float4 fo = FOLDS(float2(fp.x / 640.0, (fp.y - 0.0016 * fp.x * fp.x) / 330.0) + float2(0.30, 0.55));
    float4 fi = FOLDS(float2(fp.x * 0.80 + fp.y * 0.60, fp.y * 0.80 - fp.x * 0.60) / 250.0 + float2(0.37, 0.41));
    float2 fold = (fo.xy - 0.5) * 2.0 * 1.15 + (fi.xy - 0.5) * 2.0 * 0.42;
    slope += fold * slack * 1.25 * S(0.0, 5.0, inner);
    // Tendu entre deux pilules, il fait quelques plis fins.
    slope += (fi.xy - 0.5) * 0.34 * tight * S(0.0, 5.0, inner);

    slope += pucker * S(0.0, 5.0, inner);
    // Quand il cède, des rayons partent du trou.
    if (pull.z > 0.002) {
        float2 v = p - T.xy;
        float l = max(length(v), 0.001);
        float2 u = v / l;
        float ray = noise2(u * 13.0 + float2(40.0, 40.0)) - 0.5;
        slope += float2(-u.y, u.x) * ray * 2.6 * pull.z * S(T.w * 0.7, T.w * 1.05, l) * S(T.w * 3.6, T.w * 1.1, l) * S(0.0, 5.0, inner);
    }

    // Sous le ruban de la fermeture éclair, le plastique est tenu à plat.
    slope *= 1.0 - 0.85 * S(20.0, 12.0, abs(p.y - (B.y + 27.0))) * seal;

    // Le film colle au haut de la pilule par plaques : des reflets larges, aux bords nets.
    float2 st = float2(p.x * 0.78 - p.y * 0.62, p.x * 0.62 + p.y * 0.78);
    float patch1 = noise2(st / float2(30.0, 8.5) + float2(3.1, 7.7)) * 0.74 + noise2(st / float2(13.0, 5.0)) * 0.26;
    float2 sun = normalize(float2(-0.62, -0.78));
    float blot = S(0.22, 0.50, dot(slope, sun)) * S(0.50, 0.555, patch1) * S(0.35, 0.8, tight) * S(1.25, 0.9, length(slope));

    float2 lit = studio(slope);
    lit.x = max(lit.x, blot * 0.9);
    float white = lit.x;
    // Le film vide et lâche laisse passer la lumière : ses creux restent clairs.
    float gray = lit.y * (1.0 - 0.52 * low * (1.0 - tight));
    // Deux plis très légers en travers, comme un film qui a été plié.
    float2 m = (p - B.xy) / B.zw - float2(0.48, 0.60);
    float veil = 0.010 * (S(0.030, 0.0, abs(m.y - m.x * 0.92 + 0.012 * sin(m.x * 9.0))) + S(0.026, 0.0, abs(m.y + m.x * 1.15))) * S(0.42, 0.10, length(m));

    float3 col = under;
    float on = cover;
    if (cover < 0.999) {
        float3 glass = under * (1.0 - shadow * 0.75);
        if (tintW > 0.001) glass = mix(glass, tint / tintW, 0.13 * sat(tintW));
        glass *= 1.0 - gray * 1.35 - veil;
        col = mix(glass, under * (1.0 - gray * 0.30), on);
    } else {
        col = under * (1.0 - gray * 0.30);
    }
    // Sous le plastique, les couleurs pâlissent un peu.
    col = mix(col, float3(0.96, 0.96, 0.965), 0.085 * on * tight);
    float bright = white * mix(0.92, 0.80, on);
    col = mix(col, float3(1.0, 1.0, 1.0), bright);

    // Le galon : une bande de tissu (gap 0) ou de cuir (gap 1), bombée, et sa piqûre en pointillé.
    float flatRim = S(rim + 0.6, rim - 0.6, D0);
    float3 cloth = mix(float3(0.925, 0.925, 0.93), float3(0.80, 0.58, 0.40), sat(gap));
    float round1 = sat(D0 / rim) * 2.0 - 1.0;
    float3 band = cloth * (1.0 - 0.10 * round1 * round1) * (1.0 + 0.045 * dot(g, float2(0.54, 0.84)));
    float turn = atan2(p.y - (B.y + B.w * 0.56), p.x - (B.x + B.z * 0.5));
    float stitch = S(1.0, 0.25, abs(D0 - rim * 0.5)) * step(fract(turn * 27.0), 0.60);
    band = mix(band, cloth * 0.70, stitch * 0.85);
    col = mix(col, band, flatRim);
    col = mix(col, cloth * 0.80, S(1.1, 0.2, abs(D0 - 0.5)) * 0.70);
    col = mix(col, cloth * 0.78, S(1.0, 0.1, abs(D0 - rim)) * 0.70);
    col = mix(col, float3(1.0, 1.0, 1.0), S(1.2, 0.2, abs(D0 - rim - 1.6)) * 0.70);

    // La fermeture éclair, par-dessus tout. pull.w : de combien elle est ouverte.
    if (seal > 0.5 && cols < 1.5) {
        float4 z = zipper(p, B, pull.w, px);
        col = mix(col, z.rgb, z.a);
    }

    // La déchirure : un trou en étoile, aux lambeaux blancs.
    float hole = 0.0;
    if (T.z > 0.001) {
        float2 v = p - T.xy;
        float l = max(length(v), 0.001);
        float an = atan2(v.y, v.x);
        float2 u = v / l;
        float teeth = abs(fract(an * 15.0 / 6.2831853 + 0.7 * noise2(u * 2.2 + float2(5.0, 9.0))) - 0.5) * 2.0;
        teeth = teeth * teeth * (3.0 - 2.0 * teeth);
        float jag = 1.0 + 0.22 * (teeth - 0.5) * (0.45 + 1.1 * noise2(u * 5.0 + float2(3.0, 1.0))) + 0.20 * (noise2(u * 2.6 + float2(9.0, 2.0)) - 0.5);
        float r = l / (T.w * T.z * jag);
        float thin = 1.0 / max(T.w * T.z, 4.0);
        hole = S(1.0 + 0.6 * thin, 1.0 - 0.6 * thin, r);
        float show = S(0.0, 0.10, T.z);
        // Le bord du film : une ombre fine, puis un liseré clair.
        col = mix(col, float3(1.0, 1.0, 1.0), S(6.5 * thin, 1.0 * thin, abs(r - 1.0 - 3.2 * thin)) * 0.72 * show);
        if (mode < 0.5) col = mix(col, mix(float3(0.988, 0.988, 0.989), under, cover), hole);
        col = mix(col, float3(0.70, 0.70, 0.71), S(1.7 * thin, 0.3 * thin, abs(r - 1.0)) * 0.55 * show * (mode < 0.5 ? 1.0 : 0.0));
        // Le contour de la poche reste, à peine visible.
        col = mix(col, float3(0.80, 0.80, 0.805), S(1.1, 0.2, abs(D0 - 0.5)) * 0.35 * hole);
    }

    float alpha = S(0.0, -px, d);
    if (mode > 0.5) {
        float a = sat(bright * 0.9 + flatRim * 0.0) * alpha * (1.0 - hole);
        return float4(a, a, a, a);
    }
    return float4(col * alpha, alpha);
}

// ---------------------------------------------------------------- une pilule en relief, dans l'espace

static float solid(float3 p, float kind, float L, float R) {
    if (kind > 1.5 && kind < 3.5) {
        p.x -= clamp(p.x, -L, L);
        return length(p) - R;
    }
    if (kind > 4.5 && kind < 5.5) {
        float r2 = R * 0.16;
        float h = R * 1.45;
        float2 q = float2(length(float2(p.x, p.z)), -(p.y - R * 0.42));
        float b = (R - r2) / h;
        float a = sqrt(1.0 - b * b);
        float k = dot(q, float2(-b, a));
        if (k > a * h) return length(q - float2(0.0, h)) - r2;
        if (k > 0.0) return dot(q, float2(a, b)) - R;
        return length(q) - R;
    }
    float o = outline(p.xy, kind, L, R).x;
    float bev = kind > 6.5 ? R * 0.02 : kind > 5.5 ? R * 0.075 : R * 0.19;
    float thick = kind > 6.5 ? R * 0.03 : kind > 5.5 ? R * 0.13 : R * 0.33;
    float dome = (kind > 6.5 ? 0.0 : 0.05) * R * (1.0 - dot(p.xy, p.xy) / (R * R + L * L));
    float2 d = float2(o + bev, abs(p.z) - (thick + dome) + bev);
    return min(max(d.x, d.y), 0.0) + length(max(d, float2(0.0, 0.0))) - bev;
}

// Ouverte de `open` : deux moitiés qui s'écartent. Rend la distance, et en y la moitié (−1 ou 1).
static float2 opened(float3 p, float kind, float L, float R, float open) {
    if (open < 0.001) return float2(solid(p, kind, L, R), 0.0);
    float best = 1e5;
    float who = 0.0;
    bool cap = kind > 1.5 && kind < 3.5;
    for (int i = 0; i < 2; i++) {
        float s = i == 0 ? -1.0 : 1.0;
        float3 q = p;
        float cut;
        if (cap || (kind > 0.5 && kind < 1.5)) {
            q.x -= s * open * R * 0.42;
            float jag = cap ? 0.0 : (noise2(float2(q.y * 9.0 / R, 3.0)) - 0.5) * R * 0.14;
            cut = -s * (q.x + jag);
        } else {
            // La cassure suit le trait, un peu irrégulière.
            q.y -= s * open * R * 0.30;
            q.x += s * open * R * 0.10;
            float an = -s * open * 0.10;
            q.xy = float2(q.x * cos(an) - q.y * sin(an), q.x * sin(an) + q.y * cos(an));
            float jag = (noise2(float2(q.x * 8.0 / R + 4.0, q.z * 5.0 / R)) - 0.5) * R * 0.17;
            cut = -s * (q.y + jag);
        }
        float d = solid(q, kind, L, R);
        if (cap) d = max(d, -(solid(q, kind, L, R) + R * 0.10));     // une coque creuse
        d = max(d, cut * 0.9);
        if (d < best) { best = d; who = s; }
    }
    return float2(best, who);
}

// M : les trois axes de la pilule dans l'espace de l'écran. p : point de l'écran, centré, en points.
static float4 pillColor(float2 p, float px, float3 X, float3 Y, float3 Z, float4 shape, float3 c1, float3 c2) {
    float kind = shape.x;
    float L = shape.y;
    float R = shape.z;
    float open = shape.w;
    float far = L + R * 1.7 + open * R;
    float t = -far;
    float d = 0.0;
    float near = 1e5;
    float3 q = float3(0.0, 0.0, 0.0);
    bool hit = false;
    for (int i = 0; i < 44; i++) {
        float3 w = float3(p, -t);
        q = float3(dot(w, X), dot(w, Y), dot(w, Z));
        d = opened(q, kind, L, R, open).x;
        near = min(near, d);
        if (d < 0.02) { hit = true; break; }
        t += d * 0.92;
        if (t > far) break;
    }
    // Un bord lissé : on accepte de frôler la surface à moins d'un pixel.
    float a = hit ? 1.0 : S(px * 1.1, 0.0, near);
    if (a < 0.002) return float4(0.0, 0.0, 0.0, 0.0);
    float e = R * 0.012 + 0.02;
    float d0 = opened(q, kind, L, R, open).x;
    float3 nl = float3(opened(q + float3(e, 0.0, 0.0), kind, L, R, open).x - d0,
                       opened(q + float3(0.0, e, 0.0), kind, L, R, open).x - d0,
                       opened(q + float3(0.0, 0.0, e), kind, L, R, open).x - d0);
    nl = nl / max(length(nl), 0.00001);
    float face = S(0.80, 0.97, abs(nl.z));
    float2 gr = open > 0.001 ? float2(0.0, 0.0) : groove(q.xy / R, kind, L / R) * face;
    if (kind > 0.5 && kind < 1.5) nl.x += gr.x * 0.62; else nl.y += gr.x * 0.62;
    nl = normalize(nl);
    float3 n = X * nl.x + Y * nl.y + Z * nl.z;
    float2 qr = q.xy / R;
    if (kind > 2.5 && kind < 5.5) qr = p / R;
    if (open > 0.001 && kind > 1.5 && kind < 2.5) qr.x = opened(q, kind, L, R, open).y;
    float3 col = pillLight(n, qr, kind, L / R, c1, c2, face) * (1.0 - 0.035 * gr.y);
    if (open > 0.001) {
        // L'intérieur de la cassure est plus pâle ; l'intérieur d'une gélule, dans l'ombre.
        float in1 = solid(q, kind, L, R);
        bool cap = kind > 1.5 && kind < 3.5;
        float cutFace = cap ? 0.0 : S(0.55, 0.9, abs(nl.y)) * S(0.05, 0.12, open) * S(-R * 0.02, -R * 0.12, in1);
        col = mix(col, mix(col, float3(1.0, 1.0, 1.0), 0.35), cutFace);
        if (cap && n.z < 0.0) col *= 0.7;
    }
    return float4(col * a, a);
}
//CORE-END

[[ stitchable ]] half4 pouch(float2 position, half4 color, float px, float4 frame, float4 shape, float4 tear, float4 pull, float mode, float seal,
                             device const float *D, int count, texture2d<half> folds) {
    return half4(pouchColor(position, px, frame, shape, tear, pull, mode, seal, 0.0, D, count, folds));
}

[[ stitchable ]] half4 pill(float2 position, half4 color, float2 center, float px, float3 X, float3 Y, float3 Z, float4 shape, float3 c1, float3 c2) {
    return half4(pillColor(position - center, px, X, Y, Z, shape, c1, c2));
}
