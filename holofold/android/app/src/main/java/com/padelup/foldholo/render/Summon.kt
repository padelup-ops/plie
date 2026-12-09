package com.padelup.foldholo.render

import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/** L'apparition de l'objet, reprise de SceneManager.swift : mêmes durées, mêmes courbes. */
object Summon {
    /** Le temps que met l'objet à apparaître, et à repartir, en secondes. */
    const val RISE_TIME = 1.25f
    const val FALL_TIME = 0.6f

    /** Où en est l'apparition `since` secondes après l'appel (`up`) ou le renvoi, partie de `from` : de 0 à 1. */
    fun rise(from: Float, since: Float, up: Boolean): Float {
        val start = if (from.isFinite()) from.coerceIn(0f, 1f) else if (up) 0f else 1f
        if (!since.isFinite() || since < 0f) return if (up) 1f else 0f
        val moved = since / (if (up) RISE_TIME else FALL_TIME)
        return (if (up) start + moved else start - moved).coerceIn(0f, 1f)
    }

    /** La hauteur des faisceaux, de 0 à 1 : ils montent pendant le premier cinquième de l'apparition. */
    fun beams(rise: Float): Float {
        if (!rise.isFinite()) return 1f
        val x = (rise / 0.2f).coerceIn(0f, 1f)
        return x * x * (3f - 2f * x)
    }

    /** La part de l'objet révélée, de bas en haut : elle commence quand les faisceaux sont presque montés. */
    fun reveal(rise: Float): Float = if (!rise.isFinite()) 1f else ((rise - 0.16f) / 0.84f).coerceIn(0f, 1f)

    /** Un objet qui vient d'être exposé monte en tremblant, de moins en moins ; il est là au bout de 0,7 s. */
    fun presence(age: Float): Float {
        if (!age.isFinite() || age < 0f || age >= 0.7f) return 1f
        val r = age / 0.7f
        val smooth = r * r * (3f - 2f * r)
        val flicker = 0.5f + 0.5f * sin(age * 70f)
        return min(1f, max(0.04f, smooth * (1f - 0.55f * (1f - r) * flicker)))
    }
}
