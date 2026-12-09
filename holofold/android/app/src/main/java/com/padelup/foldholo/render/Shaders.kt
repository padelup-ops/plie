package com.padelup.foldholo.render

/** Les programmes de dessin, en GLSL ES 3.00. */
object Shaders {
    private const val HEAD = "#version 300 es\nprecision highp float;\n"

    /**
     * L'apparition, commune à toutes les matières d'un objet : rien n'est dessiné au-dessus de la hauteur `uCut` du
     * monde, et la tranche de `uBand` mètres juste en dessous brille d'un bleu pâle (comme Reveal sur iOS).
     */
    private const val REVEAL = """
        uniform float uCut;
        uniform float uBand;
        uniform float uPresence;
        vec3 revealed(vec3 c) {
            if (vWorld.y > uCut) discard;
            float edge = 1.0 - smoothstep(0.0, max(uBand, 0.00001), uCut - vWorld.y);
            return c * uPresence + vec3(0.72, 0.9, 1.0) * (edge * edge * 2.6);
        }
    """

    /** Tout ce qui se pose dans le monde : position, normale et coordonnées dans le monde. */
    const val VERTEX = HEAD + """
        layout(location = 0) in vec3 aPosition;
        layout(location = 1) in vec3 aNormal;
        layout(location = 2) in vec2 aUv;
        uniform mat4 uViewProjection;
        uniform mat4 uModel;
        out vec3 vWorld;
        out vec3 vNormal;
        out vec2 vUv;
        void main() {
            vec4 world = uModel * vec4(aPosition, 1.0);
            vWorld = world.xyz;
            vNormal = mat3(uModel) * aNormal;
            vUv = aUv;
            gl_Position = uViewProjection * world;
        }
    """

    /**
     * Le mur et le sol du décor : du noir et de petits points blancs, sans éclairage. Les coordonnées de texture sont
     * des mètres dans le plan, comptés depuis l'arête où le sol rejoint le mur. Le sol sort du noir entre `uDark` et
     * `uLit` (distances au mur) pour arriver à son gris ; la montée est tramée pour ne pas faire de paliers.
     */
    const val ROOM = HEAD + """
        in vec3 vWorld;
        in vec3 vNormal;
        in vec2 vUv;
        uniform float uPitch;
        uniform float uFloor;
        uniform float uDark;
        uniform float uLit;
        out vec4 colour;
        float hash(vec2 p) {
            p = fract(p * vec2(443.897, 441.423));
            p += dot(p, p.yx + 19.19);
            return fract((p.x + p.y) * p.x);
        }
        void main() {
            vec2 g = vUv / uPitch;
            vec2 f = fract(g) - 0.5;
            float w = max(fwidth(g.x), fwidth(g.y));
            float d = length(f);
            float disc = 1.0 - smoothstep(0.1 - w * 0.7, 0.1 + w * 0.7, d);
            // De loin, un point est plus petit qu'un pixel : il ne reste que sa part de gris moyenne (une mipmap).
            float dots = mix(disc, 0.0314, smoothstep(0.12, 0.45, w)) * 0.95 * 0.9;
            vec3 base = vec3(0.0);
            if (uFloor > 0.5) {
                float t = clamp((vUv.y - uDark) / max(uLit - uDark, 0.0001), 0.0, 1.0);
                float rise = t * t * (3.0 - 2.0 * t);
                float grain = hash(gl_FragCoord.xy) / 255.0;
                base = (vec3(0.2078, 0.2, 0.1961) * rise + grain) * 0.9;
            }
            colour = vec4(base + vec3(dots), 1.0);
        }
    """

    /**
     * L'anneau de lumière sous l'objet : un halo doux, deux cercles et des traits comme sur une graduation. Il
     * s'ajoute au sol sans rien cacher. vUv va de 0 à 1 sur le carré qui le porte.
     */
    const val HALO = HEAD + """
        in vec3 vWorld;
        in vec3 vNormal;
        in vec2 vUv;
        uniform vec3 uTint;
        uniform float uGlow;
        out vec4 colour;
        float ring(float r, float at, float width) {
            float a = fwidth(r);
            return 1.0 - smoothstep(width * 0.5 - a, width * 0.5 + a, abs(r - at));
        }
        void main() {
            vec2 p = vUv * 2.0 - 1.0;
            float r = length(p);
            float glow = r < 0.74 ? mix(0.2, 0.05, smoothstep(0.0, 0.6, r / 0.74)) * (1.0 - smoothstep(0.6, 1.0, r / 0.74)) : 0.0;
            float light = glow + 0.95 * ring(r, 0.93, 0.02) + 0.5 * ring(r, 0.72, 0.012);
            float angle = atan(p.y, p.x) / 6.2831853 * 72.0;
            float k = floor(angle + 0.5);
            float len = 0.04 + 0.11 * fract(sin(k * 12.9898) * 43758.5453);
            float across = abs(angle - k) * 6.2831853 / 72.0 * r;
            float tick = (r > 0.76 && r < 0.76 + len) ? 1.0 - smoothstep(0.004, 0.008, across) : 0.0;
            light += 0.7 * tick;
            colour = vec4(uTint * light * uGlow, 1.0);
        }
    """

    /** Un dinosaure : chaque sommet suit jusqu'à quatre os, pondérés (le « skinning » de SCNSkinner sur iOS). */
    const val DINO_VERTEX = HEAD + """
        layout(location = 0) in vec3 aPosition;
        layout(location = 1) in vec3 aNormal;
        layout(location = 3) in uvec4 aJoints;
        layout(location = 4) in vec4 aWeights;
        uniform mat4 uViewProjection;
        uniform mat4 uModel;
        uniform mat4 uBones[32];
        out vec3 vWorld;
        out vec3 vNormal;
        out vec3 vLocal;
        void main() {
            mat4 skin = uBones[aJoints.x] * aWeights.x + uBones[aJoints.y] * aWeights.y
                + uBones[aJoints.z] * aWeights.z + uBones[aJoints.w] * aWeights.w;
            vec4 local = skin * vec4(aPosition, 1.0);
            vLocal = local.xyz;
            vec4 world = uModel * local;
            vWorld = world.xyz;
            vNormal = mat3(uModel) * mat3(skin) * aNormal;
            gl_Position = uViewProjection * world;
        }
    """

    /**
     * La robe d'un dinosaure : sa couleur, éclairée par le projecteur de la pièce et par ses deux lampes (devant et
     * derrière, en hauteur), visible des deux côtés, et un peu de sa propre couleur dans l'ombre.
     */
    const val DINO = HEAD + """
        in vec3 vWorld;
        in vec3 vNormal;
        in vec3 vLocal;
        uniform vec3 uColour;
        uniform float uGlowShare;
        uniform vec3 uLight;
        uniform vec3 uLampFront;
        uniform vec3 uLampBack;
        uniform float uLamps;
        uniform vec3 uEye;
        uniform float uExposure;
        out vec4 colour;
    """ + REVEAL + """
        float lit(vec3 n, vec3 at) { return max(dot(n, normalize(at - vWorld)), 0.0); }
        void main() {
            vec3 n = normalize(vNormal);
            if (dot(n, uEye - vWorld) < 0.0) n = -n;
            vec3 albedo = pow(uColour, vec3(2.2));
            float light = 0.45 * lit(n, uLight) + uLamps * (lit(n, uLampFront) + 0.7 * lit(n, uLampBack));
            vec3 linear = albedo * light * uExposure + albedo * uGlowShare;
            colour = vec4(revealed(pow(vec3(1.0) - exp(-linear), vec3(1.0 / 2.2))), 1.0);
        }
    """


    /** Un astre : sa carte (ou sa couleur) éclairée par le projecteur au-dessus de l'objet, et un peu d'ambiance. */
    const val GLOBE = HEAD + """
        in vec3 vWorld;
        in vec3 vNormal;
        in vec2 vUv;
        uniform sampler2D uMap;
        uniform float uUseMap;
        uniform vec3 uColour;
        uniform vec3 uGlow;
        uniform vec3 uLight;
        uniform float uAmbient;
        uniform float uExposure;
        out vec4 colour;
    """ + REVEAL + """
        void main() {
            vec3 n = normalize(vNormal);
            vec3 l = normalize(uLight - vWorld);
            float lambert = max(dot(n, l), 0.0);
            vec3 albedo = uUseMap > 0.5 ? texture(uMap, vUv).rgb : uColour;
            // L'éclairage se calcule en lumière linéaire, puis revient en sRGB, comme dans SceneKit.
            vec3 linear = pow(albedo, vec3(2.2)) * (uAmbient + (1.0 - uAmbient) * lambert) * uExposure;
            // Les hautes lumières sont comprimées en douceur au lieu de brûler (une planète claire sous le projecteur).
            colour = vec4(revealed(pow(vec3(1.0) - exp(-linear), vec3(1.0 / 2.2)) + uGlow), 1.0);
        }
    """

    /** Un liseré de lumière là où le regard rase la sphère (l'atmosphère de la Terre). Il s'ajoute à l'image. */
    const val RIM = HEAD + """
        in vec3 vWorld;
        in vec3 vNormal;
        in vec2 vUv;
        uniform vec3 uEye;
        uniform vec3 uTint;
        uniform float uEdge;
        out vec4 colour;
    """ + REVEAL + """
        void main() {
            vec3 n = normalize(vNormal);
            vec3 v = normalize(uEye - vWorld);
            float rim = pow(1.0 - abs(dot(n, v)), uEdge);
            colour = vec4(revealed(uTint * rim), 1.0);
        }
    """

    /** Une surface plate d'une seule couleur, éclairée des deux côtés, un peu transparente (les anneaux). */
    const val FLAT = HEAD + """
        in vec3 vWorld;
        in vec3 vNormal;
        in vec2 vUv;
        uniform vec3 uLight;
        uniform vec3 uColour;
        uniform float uAlpha;
        out vec4 colour;
    """ + REVEAL + """
        void main() {
            float lambert = abs(dot(normalize(vNormal), normalize(uLight - vWorld)));
            colour = vec4(revealed(uColour * (0.2 + 0.8 * lambert)), uAlpha * uPresence);
        }
    """

    /**
     * Les faisceaux qui montent de l'anneau quand l'objet est appelé : leur image (34 raies tirées au sort, vives en bas,
     * éteintes en montant) est calculée une fois. vUv.x fait le tour de l'entonnoir, vUv.y monte de 0 à 1.
     */
    const val BEAMS = HEAD + """
        in vec3 vWorld;
        in vec3 vNormal;
        in vec2 vUv;
        uniform vec3 uTint;
        uniform float uShine;
        uniform sampler2D uRays;
        out vec4 colour;
        void main() {
            colour = vec4(uTint * texture(uRays, vUv).r * uShine, 1.0);
        }
    """
}
