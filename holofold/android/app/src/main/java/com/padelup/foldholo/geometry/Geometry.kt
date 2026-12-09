package com.padelup.foldholo.geometry

import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt
import kotlin.math.tan

// La géométrie des écrans, reprise un pour un de la version iOS (ScreenGeometry.swift, FrustumCalculator.swift,
// ProjectionMatrixBuilder.swift). Tout est en mètres : la scène a la taille réelle de l'écran. L'origine est au
// milieu de la charnière ; x vers la droite, y vers le haut (la table est le plan y = 0), z vers le spectateur.

/** Un vecteur à trois composantes, immuable. */
data class Vec3(val x: Float, val y: Float, val z: Float) {
    operator fun plus(o: Vec3) = Vec3(x + o.x, y + o.y, z + o.z)
    operator fun minus(o: Vec3) = Vec3(x - o.x, y - o.y, z - o.z)
    operator fun times(k: Float) = Vec3(x * k, y * k, z * k)
    operator fun unaryMinus() = Vec3(-x, -y, -z)
    infix fun dot(o: Vec3) = x * o.x + y * o.y + z * o.z
    infix fun cross(o: Vec3) = Vec3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x)
    val length: Float get() = sqrt(this dot this)
    fun normalized(): Vec3 = this * (1f / length)
    val isFinite: Boolean get() = x.isFinite() && y.isFinite() && z.isFinite()

    companion object {
        val ZERO = Vec3(0f, 0f, 0f)
    }
}

/** Un écran physique dans l'espace, par ses coins tels que les voit le spectateur : bas gauche, bas droite, haut gauche. */
data class ScreenRect(val pa: Vec3, val pb: Vec3, val pc: Vec3) {
    val pd: Vec3 get() = pb + pc - pa
    val right: Vec3 get() = (pb - pa).normalized()
    val up: Vec3 get() = (pc - pa).normalized()
    /** La normale, tournée vers le spectateur. */
    val normal: Vec3 get() = (right cross up).normalized()
    val width: Float get() = (pb - pa).length
    val height: Float get() = (pc - pa).length
    val center: Vec3 get() = (pb + pc) * 0.5f

    /** À quelle distance devant l'écran se trouve ce point (négatif : derrière). */
    fun distance(point: Vec3): Float = (point - pa) dot normal

    /** Un vrai rectangle : des coins finis, des côtés non nuls et perpendiculaires. */
    val isValid: Boolean
        get() {
            if (!pa.isFinite || !pb.isFinite || !pc.isFinite) return false
            if (width <= 0.0001f || height <= 0.0001f) return false
            return abs(right dot up) < 0.001f
        }
}

/**
 * Les écrans, en mètres. Avec `floorDepth` nul, il n'y a qu'un écran : une vitre debout. Sinon c'est un pliable à
 * moitié plié : une moitié à plat (le sol), l'autre relevée de `lift` radians (le mur).
 */
data class Layout(
    val width: Float = 0.07f,
    val wallHeight: Float = 0.15f,
    val floorDepth: Float = 0f,
    val lift: Float = (Math.PI / 2).toFloat(),
) {
    val corner: Boolean get() = floorDepth > 0f

    /**
     * Le coin à points pour cette disposition.
     * - `spread` : le rayon que l'objet balaie en tournant, en hauteurs d'objet ;
     * - `zoom` : le grossissement choisi par le spectateur (1 : l'objet remplit le coin) ;
     * - `advance` : de combien l'objet est avancé vers le spectateur, en mètres ;
     * - `middle` : la hauteur du milieu de l'objet, en hauteurs d'objet ;
     * - `stance` : le rayon de ses appuis au sol, en hauteurs d'objet.
     */
    fun cornerShow(
        spread: Float,
        zoom: Float,
        advance: Float,
        middle: Float = CORNER_PIVOT,
        stance: Float = CORNER_STANCE,
    ): CornerShow {
        val sweep = 2f * max(0.3f, spread)
        val fit = min(min(width * 0.9f, floorDepth * 1.35f) / sweep, wallHeight)
        val wanted = if (zoom.isFinite()) zoom else 1f
        val size = fit * max(ZOOM_MIN, min(ZOOM_MAX, wanted))
        val waist = size * (if (middle.isFinite()) max(0f, middle) else CORNER_PIVOT)
        val centred = waist / tan(CORNER_RISE)
        val feet = size * (if (stance.isFinite()) max(0f, stance) else CORNER_STANCE)
        val nearest = min(floorDepth / 2f, feet)
        val farthest = max(floorDepth / 2f, floorDepth - feet)
        val rest = max(nearest, min(farthest, centred))
        val depth = max(nearest, min(farthest, centred + (if (advance.isFinite()) advance else 0f)))
        val band = min(0.011f, floorDepth * 0.14f)
        val side = 0.003f
        val front = 0.006f
        val hinge = band / 2f + 0.004f
        val radius = max(band, min(width / 2f - band / 2f - side, floorDepth - front - band / 2f - hinge))
        val centre = max(hinge, floorDepth - front - band / 2f - radius)
        val halo = max(0.004f, min(width * 0.2f, depth * 0.96f))
        val columns = max(6f, (width / 0.005f).roundToInt().toFloat())
        return CornerShow(
            size = size, standDepth = depth, anchor = Vec3(0f, waist, rest), dialDepth = centre,
            dialRadius = radius, dialBand = band, haloRadius = halo, pitch = width / columns,
        )
    }

    companion object {
        const val ZOOM_MIN = 0.5f
        const val ZOOM_MAX = 1.8f
        /** D'où l'on regarde le coin tant qu'aucun visage n'est suivi : hauteur du regard (radians) et distance (mètres). */
        const val CORNER_RISE = 0.87f
        const val CORNER_DISTANCE = 0.42f
        const val CORNER_PIVOT = 0.45f
        const val CORNER_STANCE = 0.3f
    }
}

/** Le coin à points : la taille de l'objet, sa place dans son décor, et de combien ce décor est reculé. */
data class CornerShow(
    val size: Float,
    val standDepth: Float,
    /** Le décor entier est reculé de `anchor` pour que le milieu de l'objet tombe au milieu de la charnière. */
    val anchor: Vec3,
    val dialDepth: Float,
    val dialRadius: Float,
    val dialBand: Float,
    val haloRadius: Float,
    val pitch: Float,
) {
    /** L'œil tant qu'aucun visage n'est suivi : il regarde le milieu de l'objet de haut et de face. */
    val restEye: Vec3
        get() = Vec3(
            0f,
            Layout.CORNER_DISTANCE * sin(Layout.CORNER_RISE),
            standDepth - anchor.z + Layout.CORNER_DISTANCE * cos(Layout.CORNER_RISE),
        )
}

/** Les écrans de l'appareil, posés dans le monde. */
object Rig {
    data class Corner(val floor: ScreenRect, val wall: ScreenRect)

    /** Un pliable à moitié plié, posé comme un petit ordinateur portable. */
    fun corner(width: Float, floorDepth: Float, wallHeight: Float, lift: Float): Corner {
        val w = width
        val floor = ScreenRect(Vec3(-w / 2, 0f, floorDepth), Vec3(w / 2, 0f, floorDepth), Vec3(-w / 2, 0f, 0f))
        val rise = Vec3(0f, sin(lift), -cos(lift)) * wallHeight
        val wall = ScreenRect(Vec3(-w / 2, 0f, 0f), Vec3(w / 2, 0f, 0f), Vec3(-w / 2, 0f, 0f) + rise)
        return Corner(floor, wall)
    }
}

/** Les bords du champ de vision, mesurés sur le plan proche, dans le repère de l'écran. */
data class Frustum(
    val left: Float, val right: Float, val bottom: Float, val top: Float,
    val near: Float, val far: Float,
    /** La distance de l'œil au plan de l'écran, en mètres. */
    val distance: Float,
) {
    val isValid: Boolean
        get() = listOf(left, right, bottom, top, near, far, distance).all { it.isFinite() } &&
            right - left > 1e-7f && top - bottom > 1e-7f && near > 0 && far > near && distance > 0
}

/** Méthode de Kooima, « Generalized Perspective Projection ». */
object FrustumCalculator {
    /** L'œil ne s'approche jamais plus de l'écran : il ne traverse pas la vitre. */
    const val MINIMUM_DISTANCE = 0.03f

    fun offAxis(screen: ScreenRect, eye: Vec3, near: Float, far: Float, minimumDistance: Float = MINIMUM_DISTANCE): Frustum {
        val vr = screen.right
        val vu = screen.up
        val vn = screen.normal
        val va = screen.pa - eye
        val vb = screen.pb - eye
        val vc = screen.pc - eye
        val d = max(minimumDistance, -(va dot vn))
        val k = near / d
        return Frustum(
            left = (vr dot va) * k, right = (vr dot vb) * k,
            bottom = (vu dot va) * k, top = (vu dot vc) * k,
            near = near, far = far, distance = d,
        )
    }
}

/** Une matrice 4 × 4 rangée par colonnes, comme l'attend OpenGL ES. */
class Mat4(val m: FloatArray = FloatArray(16).also { it[0] = 1f; it[5] = 1f; it[10] = 1f; it[15] = 1f }) {
    operator fun get(col: Int, row: Int) = m[col * 4 + row]

    operator fun times(o: Mat4): Mat4 {
        val r = FloatArray(16)
        for (c in 0 until 4) for (row in 0 until 4) {
            var s = 0f
            for (k in 0 until 4) s += this[k, row] * o[c, k]
            r[c * 4 + row] = s
        }
        return Mat4(r)
    }

    /** Ce point (w = 1) passé par la matrice : x, y, z, w. */
    fun transform(p: Vec3): FloatArray {
        val out = FloatArray(4)
        for (row in 0 until 4) out[row] = this[0, row] * p.x + this[1, row] * p.y + this[2, row] * p.z + this[3, row]
        return out
    }

    companion object {
        fun columns(c0: FloatArray, c1: FloatArray, c2: FloatArray, c3: FloatArray) = Mat4(c0 + c1 + c2 + c3)

        fun translation(t: Vec3) = columns(
            floatArrayOf(1f, 0f, 0f, 0f), floatArrayOf(0f, 1f, 0f, 0f), floatArrayOf(0f, 0f, 1f, 0f),
            floatArrayOf(t.x, t.y, t.z, 1f),
        )

        fun scale(s: Float) = scale(s, s, s)

        fun scale(x: Float, y: Float, z: Float) = columns(
            floatArrayOf(x, 0f, 0f, 0f), floatArrayOf(0f, y, 0f, 0f), floatArrayOf(0f, 0f, z, 0f),
            floatArrayOf(0f, 0f, 0f, 1f),
        )

        fun rotationX(a: Float): Mat4 {
            val c = cos(a)
            val s = sin(a)
            return columns(
                floatArrayOf(1f, 0f, 0f, 0f), floatArrayOf(0f, c, s, 0f), floatArrayOf(0f, -s, c, 0f),
                floatArrayOf(0f, 0f, 0f, 1f),
            )
        }

        fun rotationY(a: Float): Mat4 {
            val c = cos(a)
            val s = sin(a)
            return columns(
                floatArrayOf(c, 0f, -s, 0f), floatArrayOf(0f, 1f, 0f, 0f), floatArrayOf(s, 0f, c, 0f),
                floatArrayOf(0f, 0f, 0f, 1f),
            )
        }

        fun rotationZ(a: Float): Mat4 {
            val c = cos(a)
            val s = sin(a)
            return columns(
                floatArrayOf(c, s, 0f, 0f), floatArrayOf(-s, c, 0f, 0f), floatArrayOf(0f, 0f, 1f, 0f),
                floatArrayOf(0f, 0f, 0f, 1f),
            )
        }
    }
}

/** Une caméra virtuelle complète pour un œil et un écran. */
data class EyeView(val eye: Vec3, val frustum: Frustum, val view: Mat4, val projection: Mat4) {
    val viewProjection: Mat4 get() = projection * view
}

object ProjectionMatrixBuilder {
    /** Convention OpenGL : caméra qui regarde vers −z, profondeur normalisée de −1 (proche) à 1 (loin). */
    fun openGL(f: Frustum): Mat4 {
        val w = f.right - f.left
        val h = f.top - f.bottom
        val n = f.near
        val far = f.far
        return Mat4.columns(
            floatArrayOf(2 * n / w, 0f, 0f, 0f),
            floatArrayOf(0f, 2 * n / h, 0f, 0f),
            floatArrayOf((f.right + f.left) / w, (f.top + f.bottom) / h, -(far + n) / (far - n), -1f),
            floatArrayOf(0f, 0f, -2 * far * n / (far - n), 0f),
        )
    }

    /** La vue de `screen` depuis `eye`. Le plan proche reste tout près de l'œil. */
    fun eyeView(screen: ScreenRect, eye: Vec3, near: Float = 0.02f, far: Float = 6f): EyeView {
        val frustum = FrustumCalculator.offAxis(screen, eye, near, far)
        val vr = screen.right
        val vu = screen.up
        val vn = screen.normal
        val v = Mat4.columns(
            floatArrayOf(vr.x, vu.x, vn.x, 0f),
            floatArrayOf(vr.y, vu.y, vn.y, 0f),
            floatArrayOf(vr.z, vu.z, vn.z, 0f),
            floatArrayOf(-(vr dot eye), -(vu dot eye), -(vn dot eye), 1f),
        )
        return EyeView(eye, frustum, v, openGL(frustum))
    }

    /** Où un point du monde se dessine sur l'écran, de 0 à 1 (origine en bas à gauche). Sert aux vérifications. */
    fun project(point: Vec3, screen: ScreenRect, eye: Vec3): Pair<Float, Float> {
        val v = eyeView(screen, eye)
        val clip = v.viewProjection.transform(point)
        return Pair(clip[0] / clip[3] * 0.5f + 0.5f, clip[1] / clip[3] * 0.5f + 0.5f)
    }
}

/** Un rectangle de pixels, origine en bas à gauche comme glViewport. */
data class PixelRect(val x: Int, val y: Int, val width: Int, val height: Int)

object FoldSplit {
    /**
     * Les deux zones de dessin d'un écran plié en deux à l'horizontale. `wallBottom` : la première rangée de pixels
     * (comptée depuis le haut de la fenêtre) qui n'appartient plus à la moitié relevée ; `floorTop` : la première
     * rangée de la moitié à plat. Entre les deux, la charnière elle-même, si elle a une épaisseur.
     */
    fun viewports(windowWidth: Int, windowHeight: Int, wallBottom: Int, floorTop: Int): Pair<PixelRect, PixelRect> {
        val upper = wallBottom.coerceIn(1, windowHeight - 1)
        val lower = floorTop.coerceIn(upper, windowHeight - 1)
        val wall = PixelRect(0, windowHeight - upper, windowWidth, upper)
        val floor = PixelRect(0, 0, windowWidth, windowHeight - lower)
        return Pair(wall, floor)
    }
}
