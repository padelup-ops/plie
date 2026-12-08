#include <metal_stdlib>
using namespace metal;

// La sortie du rendu en deux images. SceneKit a dessiné la scène deux fois, une par œil, dans deux images
// séparées ; ce programme les pose sur l'écran selon le mode choisi. Les deux images ne sont mêlées qu'ici.

// Les matrices d'une caméra, pour un dessin direct en Metal. Même disposition que la structure Swift du même nom
// (ProjectionMatrixBuilder.swift) : trois matrices de 64 octets, puis un float3 qui en occupe 16.
struct CameraUniforms {
    float4x4 viewMatrix;
    float4x4 projectionMatrix;
    float4x4 viewProjectionMatrix;
    float3 cameraPosition;
};

// Même disposition que la structure Swift du même nom (SpatialDepthRenderer.swift) : 48 octets.
struct StereoUniforms {
    int mode;      // 1 côte à côte, 2 anaglyphe, 3 colonnes entrelacées
    int option;    // anaglyphe : 0 couleurs, 1 gris
    float shift;   // côte à côte : décalage de chaque image, en largeurs d'image
    float unused;
    float4 lens;   // pas des lentilles (m), distance aux points de l'écran (m), décalage de pose (pas), points d'image par mètre
    float4 view;   // origine de la zone (px, px), œil : position depuis le bord gauche (m), distance à l'écran (m)
};

struct StereoVertex {
    float4 position [[position]];
    float2 uv;
};

// Un seul triangle qui couvre toute la zone.
vertex StereoVertex stereo_vertex(uint id [[vertex_id]]) {
    float2 p = float2(float((id << 1) & 2), float(id & 2));
    StereoVertex out;
    out.position = float4(p * 2.0 - 1.0, 0.0, 1.0);
    out.uv = float2(p.x, 1.0 - p.y);
    return out;
}

// Anaglyphe rouge-cyan, matrices de Dubois : elles limitent les images fantômes et gardent les couleurs.
// Les couleurs sont linéaires (les images sont lues en sRGB, l'écran est écrit en sRGB).
static float3 dubois(float3 l, float3 r) {
    const float3x3 fromLeft = float3x3(float3(0.437, -0.062, -0.048), float3(0.449, -0.062, -0.050), float3(0.164, -0.024, -0.017));
    const float3x3 fromRight = float3x3(float3(-0.011, 0.377, -0.026), float3(-0.032, 0.761, -0.093), float3(-0.007, 0.009, 1.234));
    return saturate(fromLeft * l + fromRight * r);
}

fragment float4 stereo_fragment(StereoVertex in [[stage_in]],
                                texture2d<float> left [[texture(0)]],
                                texture2d<float> right [[texture(1)]],
                                constant StereoUniforms &u [[buffer(0)]]) {
    constexpr sampler bilinear(filter::linear, address::clamp_to_edge);

    if (u.mode == 1) {
        // Côte à côte : l'image de gauche sur la moitié gauche, celle de droite sur la moitié droite.
        // Un écart positif éloigne les deux images l'une de l'autre.
        bool first = in.uv.x < 0.5;
        float x = first ? in.uv.x * 2.0 + u.shift : (in.uv.x - 0.5) * 2.0 - u.shift;
        if (x < 0.0 || x > 1.0) { return float4(0.0, 0.0, 0.0, 1.0); }
        float2 at = float2(x, in.uv.y);
        float3 color = first ? left.sample(bilinear, at).rgb : right.sample(bilinear, at).rgb;
        return float4(color, 1.0);
    }

    float3 l = left.sample(bilinear, in.uv).rgb;
    float3 r = right.sample(bilinear, in.uv).rgb;

    if (u.mode == 2) {
        if (u.option == 1) {
            const float3 weights = float3(0.2126, 0.7152, 0.0722);
            float gl = dot(l, weights), gr = dot(r, weights);
            return float4(gl, gr, gr, 1.0);
        }
        return float4(dubois(l, r), 1.0);
    }

    // Colonnes entrelacées pour un film lenticulaire (ou une barrière de parallaxe) posé sur l'écran.
    // Chaque lentille envoie vers la gauche ce qui est sous sa moitié droite, et inversement. Quand la tête se
    // déplace, la répartition glisse sous les lentilles pour que chaque œil garde son image : c'est le principe
    // de la barrière mobile de la New Nintendo 3DS, fait ici en déplaçant les colonnes plutôt que la barrière.
    float pitch = u.lens.x, gap = u.lens.y;
    float eyeDistance = max(u.view.w, 0.05);
    float x = (in.position.x - u.view.x) / u.lens.w;
    // Où est ce point sous sa lentille : de −0,5 (bord gauche) à 0,5 (bord droit).
    float under = fract(x / pitch - u.lens.z) - 0.5;
    // De quel côté du milieu des yeux part le rayon qui traverse la lentille : négatif, vers l'œil gauche.
    float side = fract((x - u.view.z) * gap / (pitch * eyeDistance) - under * (1.0 + gap / eyeDistance) + 0.5) - 0.5;
    return float4(side < 0.0 ? l : r, 1.0);
}
