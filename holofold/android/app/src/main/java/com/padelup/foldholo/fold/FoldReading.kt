package com.padelup.foldholo.fold

import com.padelup.foldholo.geometry.Layout
import kotlin.math.PI

/**
 * Ce que l'on sait de l'écran à cet instant, et d'où vient chaque valeur. Rien n'est deviné en silence : une
 * valeur supposée le dit.
 */
data class FoldReading(
    /** La fenêtre de l'app, en pixels. */
    val windowWidth: Int,
    val windowHeight: Int,
    /** Le pli tel que le décrit Jetpack WindowManager ; `null` : aucun pli dans cette fenêtre. */
    val fold: Fold?,
    /** L'angle entre les deux moitiés, en degrés (180 : à plat), lu sur Sensor.TYPE_HINGE_ANGLE ; `null` : pas de capteur. */
    val hingeDegrees: Float?,
    /** La densité de pixels annoncée par le système (DisplayMetrics.xdpi / ydpi). Elle n'est pas vérifiée. */
    val xdpi: Float,
    val ydpi: Float,
) {
    data class Fold(
        /** HALF_OPENED : à moitié plié ; FLAT : ouvert à plat. */
        val halfOpened: Boolean,
        /** Vrai : le pli traverse la fenêtre de gauche à droite (une moitié en haut, une en bas). */
        val horizontal: Boolean,
        /** Le pli dans la fenêtre, en pixels depuis le haut : sa première et sa dernière rangée. */
        val top: Int,
        val bottom: Int,
    )

    /**
     * À moitié plié d'après le capteur de charnière : un angle mesuré entre les deux moitiés, loin du fermé et du
     * tout ouvert. Certains systèmes (l'émulateur en est un) décrivent le pli comme « à plat » alors que le capteur
     * mesure bien un angle : la mesure l'emporte, et l'app dit d'où vient la posture.
     */
    val halfOpenedByHinge: Boolean
        get() = hingeDegrees != null && hingeDegrees in HALF_OPEN_RANGE

    /** Le coin est possible : un pli horizontal, à moitié plié, qui laisse de la place en haut et en bas. */
    val cornerReady: Boolean
        get() = fold != null && (fold.halfOpened || halfOpenedByHinge) && fold.horizontal &&
            fold.top > 0 && fold.bottom < windowHeight

    /** Vrai si seule la mesure de la charnière dit que l'appareil est à moitié plié. */
    val postureFromHinge: Boolean get() = cornerReady && fold?.halfOpened == false

    /** Les écrans en mètres, si le coin est possible. */
    fun layout(): Layout? {
        val f = fold ?: return null
        if (!cornerReady || xdpi <= 0f || ydpi <= 0f) return null
        val metresPerInch = 0.0254f
        return Layout(
            width = windowWidth / xdpi * metresPerInch,
            wallHeight = f.top / ydpi * metresPerInch,
            floorDepth = (windowHeight - f.bottom) / ydpi * metresPerInch,
            lift = lift,
        )
    }

    /** De combien la moitié du haut est relevée au-dessus de la table, en radians. */
    val lift: Float
        get() = hingeDegrees?.let { (PI - Math.toRadians(it.toDouble())).toFloat().coerceIn(0.05f, PI.toFloat() - 0.05f) }
            ?: SUPPOSED_LIFT

    /** Vrai si l'angle est mesuré ; faux s'il est supposé (pas de capteur de charnière). */
    val liftMeasured: Boolean get() = hingeDegrees != null

    companion object {
        /** L'angle supposé quand l'appareil n'a pas de capteur de charnière : la moitié du haut bien droite. */
        val SUPPOSED_LIFT = (PI / 2).toFloat()
        /** Les angles de charnière (degrés) que l'on tient pour « à moitié plié ». */
        val HALF_OPEN_RANGE = 20f..160f
    }
}
