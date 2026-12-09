package com.padelup.foldholo.tracking

import com.padelup.foldholo.geometry.Vec3
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.sin

/**
 * L'optique de la caméra avant telle que la décrit Camera2 (LENS_INFO_AVAILABLE_FOCAL_LENGTHS et
 * SENSOR_INFO_PHYSICAL_SIZE). Ce sont des valeurs annoncées par le fabricant, pas une calibration.
 */
data class Optics(val focalMm: Float, val sensorWidthMm: Float, val sensorHeightMm: Float) {
    val isUsable: Boolean get() = focalMm > 0f && sensorWidthMm > 0f && sensorHeightMm > 0f

    /**
     * La focale en pixels de l'image analysée (avant rotation : `bufferWidth` suit le grand côté du capteur).
     * Si l'image n'a pas le format du capteur, elle en est une découpe au centre : le côté entièrement couvert
     * donne l'échelle. C'est une approximation, signalée comme telle.
     */
    fun focalPixels(bufferWidth: Int, bufferHeight: Int): Float =
        focalMm * max(bufferWidth / sensorWidthMm, bufferHeight / sensorHeightMm)
}

/** Où est la caméra et comment elle est tournée, dans le monde. */
data class CameraPose(val origin: Vec3, val right: Vec3, val up: Vec3, val out: Vec3) {
    fun point(p: Vec3): Vec3 = origin + right * p.x + up * p.y + out * p.z

    companion object {
        /**
         * La caméra est sur la moitié relevée (le mur), à `across` mètres à droite du milieu de l'écran et à `along`
         * mètres de la charnière, en montant le long de la moitié relevée.
         */
        fun onWall(lift: Float, across: Float, along: Float): CameraPose {
            val up = Vec3(0f, sin(lift), -cos(lift))
            return CameraPose(Vec3(across, 0f, 0f) + up * along, Vec3(1f, 0f, 0f), up, Vec3(0f, cos(lift), sin(lift)))
        }

        /** La caméra est sur la moitié à plat (le sol), à `along` mètres de la charnière vers le spectateur. */
        fun onFloor(across: Float, along: Float): CameraPose =
            CameraPose(Vec3(across, 0f, along), Vec3(1f, 0f, 0f), Vec3(0f, 0f, -1f), Vec3(0f, 1f, 0f))
    }
}

object EyeMath {
    /** L'écart moyen entre les deux yeux d'un adulte, en mètres. Il n'est pas mesuré : la distance qui en découle est estimée. */
    const val SUPPOSED_INTEROCULAR = 0.063f

    /**
     * Le milieu des deux yeux dans le repère de la caméra, tournée comme l'écran : x vers la droite de l'écran, y vers
     * son haut, z vers le spectateur. Les yeux sont donnés en pixels dans l'image redressée (x vers la droite, y vers
     * le bas), telle que la voit la caméra avant, sans effet miroir : la droite de l'image est la gauche de l'écran.
     * `null` si les yeux sont confondus.
     */
    fun eyeInCamera(
        left: Pair<Float, Float>,
        right: Pair<Float, Float>,
        imageWidth: Int,
        imageHeight: Int,
        focalPixels: Float,
        interocular: Float = SUPPOSED_INTEROCULAR,
    ): Vec3? {
        val gap = hypot(right.first - left.first, right.second - left.second)
        if (gap < 1f || focalPixels <= 0f) return null
        val z = focalPixels * interocular / gap
        val mx = (left.first + right.first) / 2f - imageWidth / 2f
        val my = (left.second + right.second) / 2f - imageHeight / 2f
        return Vec3(-mx / focalPixels * z, -my / focalPixels * z, z)
    }
}

/** Le filtre « 1 € », repris de la version iOS : il lisse beaucoup à l'arrêt et presque plus quand la tête bouge. */
class OneEuroFilter(private val calm: Float = 1.2f, private val lively: Float = 22f) {
    private var value: Float? = null
    private var speed = 0f

    fun reset() {
        value = null
        speed = 0f
    }

    private fun blend(cutoff: Float, dt: Float) = 1f / (1f + 1f / (2f * Math.PI.toFloat() * cutoff * dt))

    fun step(x: Float, dt: Float): Float {
        val last = value
        if (last == null || dt <= 0f) {
            value = x
            return x
        }
        speed += ((x - last) / dt - speed) * blend(1f, dt)
        val out = last + (x - last) * blend(calm + lively * abs(speed), dt)
        value = out
        return out
    }
}

/** Les trois filtres d'un point. */
class PointFilter {
    private val x = OneEuroFilter()
    private val y = OneEuroFilter()
    private val z = OneEuroFilter()

    fun reset() {
        x.reset(); y.reset(); z.reset()
    }

    fun step(p: Vec3, dt: Float) = Vec3(x.step(p.x, dt), y.step(p.y, dt), z.step(p.z, dt))
}

/** Un passage doux d'un point à un autre, pour revenir à l'œil de repos quand le visage est perdu. */
fun ease(from: Vec3, to: Vec3, dt: Float, seconds: Float = 0.35f): Vec3 {
    val k = 1f - exp(-dt / seconds)
    return from + (to - from) * k
}
