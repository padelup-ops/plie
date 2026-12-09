package com.padelup.foldholo.render

import com.padelup.foldholo.geometry.Mat4
import com.padelup.foldholo.geometry.Vec3
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.sin
import kotlin.math.sqrt
import kotlin.random.Random

/**
 * Le sapin de Noël, repris de festiveTree() sur iOS : quatre étages de branches, une guirlande dont les couleurs passent
 * l'une après l'autre, des boules, une étoile qui tourne et palpite, trois cadeaux qui sautent à tour de rôle, et de la
 * neige. Les tirages au sort (place des boules et des flocons) ne sont pas ceux d'iOS : seul l'aspect est repris.
 */
class FestiveTree : Exhibit {
    override val id = Gallery.FESTIVE
    override val stance = 0.38f

    private val mound = Mesh.sphere(48)
    private val trunk = Mesh.cylinder(0.04f, 0.14f)
    private data class Tier(val base: Float, val radius: Float, val height: Float, val mesh: Mesh)
    private val tiers = listOf(
        Triple(0.11f, 0.3f, 0.3f), Triple(0.27f, 0.245f, 0.27f), Triple(0.43f, 0.19f, 0.25f), Triple(0.58f, 0.135f, 0.23f),
    ).map { (b, r, h) -> Tier(b, r, h, Mesh.cone(r, h)) }
    private val greens = intArrayOf(0x1F6B3A, 0x237A42, 0x2A8A4B, 0x319A55)
    private val hues = intArrayOf(0xFF4B4B, 0xFFC83D, 0x4BA3FF, 0x5BE37A, 0xFFFFFF)
    private val bulb = Mesh.sphere(12)
    private val bulbs = (0 until 44).map { i ->
        val s = i / 43f
        val y = 0.15f + 0.62f * s
        val a = s * 2f * PI.toFloat() * 5.5f
        val r = girth(y) + 0.012f
        Vec3(cos(a) * r, y, sin(a) * r)
    }
    private val baubleColours = intArrayOf(0xD62B3A, 0xE8B43A, 0xC9D3E0)
    private val ball = Mesh.sphere(20)
    private val baubles: List<Pair<Vec3, Int>>
    private val star = Mesh.star(0.075f, 0.032f, 0.022f)
    private data class Wrap(val side: Float, val tall: Float, val paper: Int, val ribbon: Int, val turn: Float)
    private val wraps = listOf(
        Wrap(0.11f, 0.09f, 0xC8283C, 0xFFE08A, 0.5f), Wrap(0.09f, 0.12f, 0x2D6FD1, 0xFFFFFF, 2.6f),
        Wrap(0.085f, 0.07f, 0xF2C94C, 0xC8283C, 4.5f),
    )
    private val boxes = wraps.map { w ->
        Triple(Mesh.box(w.side, w.tall, w.side), Mesh.box(w.side * 1.02f, w.tall * 1.02f, w.side * 0.2f), Mesh.box(w.side * 0.2f, w.tall * 1.02f, w.side * 1.02f))
    }
    private val knot = Mesh.sphere(14)
    private data class Flake(val x: Float, val z: Float, val size: Float, val speed: Float, val phase: Float)
    private val flakes: List<Flake>

    init {
        val dice = Random(24)
        baubles = tiers.flatMapIndexed { k, tier ->
            val count = 6 - k
            (0 until count).map { j ->
                val a = (j + dice.nextFloat() * 0.5f) / count * 2f * PI.toFloat() + k * 0.7f
                val r = tier.radius * 0.93f
                Vec3(cos(a) * r, tier.base + 0.012f, sin(a) * r) to baubleColours[(j + k) % baubleColours.size]
            }
        }
        flakes = (0 until 46).map {
            val a = dice.nextFloat() * 2f * PI.toFloat()
            val r = 0.08f + 0.4f * sqrt(dice.nextFloat())
            Flake(cos(a) * r, sin(a) * r, 0.0045f + 0.003f * dice.nextFloat(), 0.07f + 0.06f * dice.nextFloat(), dice.nextFloat())
        }
    }

    /** Le rayon du sapin à une hauteur : celui de l'étage le plus large à cet endroit. */
    private fun girth(y: Float): Float {
        var widest = 0f
        for ((base, radius, height) in listOf(
            Triple(0.11f, 0.3f, 0.3f), Triple(0.27f, 0.245f, 0.27f), Triple(0.43f, 0.19f, 0.25f), Triple(0.58f, 0.135f, 0.23f),
        )) if (y >= base && y <= base + height) widest = max(widest, radius * (1 - (y - base) / height))
        return widest
    }

    override fun draw(d: Painter, age: Float) {
        val t = age
        val at = d.stand
        // Le pied : un tapis de neige et le tronc.
        d.solid(at * Mat4.scale(0.4f, 0.4f * 0.06f, 0.4f), mound, Kit.rgb(0xF4F8FF))
        d.solid(at * Mat4.translation(Vec3(0f, 0.07f, 0f)), trunk, Kit.rgb(0x6B4A32))
        for ((k, tier) in tiers.withIndex()) {
            d.solid(at * Mat4.translation(Vec3(0f, tier.base + tier.height / 2, 0f)), tier.mesh, Kit.rgb(greens[k]))
        }
        // La guirlande : chaque couleur passe à son tour.
        for ((i, p) in bulbs.withIndex()) {
            val k = i % hues.size
            val wave = 0.5f + 0.5f * sin(t * 3.2f - k * 2f * PI.toFloat() / hues.size)
            val c = Kit.rgb(hues[k])
            d.solid(at * Mat4.translation(p) * Mat4.scale(0.013f), bulb, c, glow = c * (0.35f + 2.4f * wave * wave) * 0.35f)
        }
        for ((p, hex) in baubles) d.solid(at * Mat4.translation(p) * Mat4.scale(0.024f), ball, Kit.rgb(hex))
        // L'étoile tourne lentement et palpite.
        val beat = 1f + 0.07f * sin(t * 2.6f)
        d.solid(
            at * Mat4.translation(Vec3(0f, 0.865f, 0f)) * Mat4.rotationY(t * 0.9f) * Mat4.scale(beat), star,
            Kit.rgb(0xFFD86B), glow = Kit.rgb(0xFFC94A) * ((1.2f + 0.5f * sin(t * 2.6f)) * 0.4f),
        )
        // Les cadeaux : un petit saut toutes les trois secondes, chacun son tour.
        for ((k, w) in wraps.withIndex()) {
            val turn = ((t / 3f + k.toFloat() / wraps.size) % 1f + 1f) % 1f
            val hop = if (turn < 0.16f) sin(turn / 0.16f * PI.toFloat()) else 0f
            val gift = at * Mat4.translation(Vec3(cos(w.turn) * 0.3f, 0.035f * hop, sin(w.turn) * 0.3f)) *
                Mat4.rotationY(0.4f - w.turn) * Mat4.scale(1f - 0.05f * hop, 1f + 0.08f * hop, 1f - 0.05f * hop)
            val middle = gift * Mat4.translation(Vec3(0f, w.tall / 2, 0f))
            val (paper, bandA, bandB) = boxes[k]
            d.solid(middle, paper, Kit.rgb(w.paper))
            d.solid(middle, bandA, Kit.rgb(w.ribbon))
            d.solid(middle, bandB, Kit.rgb(w.ribbon))
            for (lean in floatArrayOf(-1f, 1f)) {
                d.solid(
                    gift * Mat4.translation(Vec3(lean * w.side * 0.13f, w.tall + w.side * 0.07f, 0f)) *
                        Mat4.scale(w.side * 0.16f, w.side * 0.16f * 0.6f, w.side * 0.16f * 0.7f),
                    knot, Kit.rgb(w.ribbon),
                )
            }
        }
        // La neige : des flocons qui tombent en se balançant, et recommencent en haut.
        for (f in flakes) {
            val fall = abs((t * f.speed + f.phase) % 1f)
            val p = Vec3(f.x + 0.018f * sin(t * 1.3f + f.phase * 20f), 0.98f * (1f - fall), f.z + 0.018f * cos(t * 1.1f + f.phase * 14f))
            d.solid(at * Mat4.translation(p) * Mat4.scale(f.size), bulb, Vec3(1f, 1f, 1f), glow = Vec3(0.6f, 0.6f, 0.6f))
        }
    }
}
