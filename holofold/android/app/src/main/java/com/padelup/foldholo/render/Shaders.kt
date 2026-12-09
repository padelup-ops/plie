package com.padelup.foldholo.render

/** Les programmes de dessin, en GLSL ES 3.00. */
object Shaders {
    private const val HEAD = "#version 300 es\nprecision highp float;\n"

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
            colour = vec4(revealed(pow(linear, vec3(1.0 / 2.2)) + uGlow), 1.0);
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
     * Les faisceaux qui montent de l'anneau quand l'objet est appelé : 34 raies de lumière tirées au sort, vives en bas
     * et qui s'éteignent en montant. vUv.x fait le tour de l'entonnoir, vUv.y monte de 0 à 1.
     */
    const val BEAMS = HEAD + """
        in vec3 vWorld;
        in vec3 vNormal;
        in vec2 vUv;
        uniform vec3 uTint;
        uniform float uShine;
        out vec4 colour;
        float random(float k) { return fract(sin(k * 12.9898 + 4.1) * 43758.5453); }
        void main() {
            float light = 0.0;
            for (int i = 0; i < 34; i++) {
                float k = float(i);
                float x = random(k);
                float width = (5.0 + 22.0 * random(k + 40.0)) / 512.0;
                float shine = 0.16 + 0.5 * random(k + 80.0);
                float reach = 0.55 + 0.45 * random(k + 120.0);
                float dx = abs(fract(vUv.x - x + 0.5) - 0.5);
                float across = (dx < width * 0.125 ? 1.0 : 0.0) * 0.33 + (dx < width * 0.3 ? 1.0 : 0.0) * 0.33
                    + (dx < width * 0.5 ? 1.0 : 0.0) * 0.34;
                float t = clamp(vUv.y / reach, 0.0, 1.0);
                float along = t < 0.5 ? mix(1.0, 0.4, t * 2.0) : mix(0.4, 0.0, (t - 0.5) * 2.0);
                light += across * along * shine;
            }
            colour = vec4(uTint * min(light, 1.5) * uShine, 1.0);
        }
    """
}
