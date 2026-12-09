package com.padelup.foldholo.render

import android.content.res.AssetManager
import android.graphics.Bitmap
import android.opengl.GLES30
import android.opengl.GLUtils
import com.padelup.foldholo.geometry.Mat4
import com.padelup.foldholo.geometry.Vec3
import kotlin.math.cos
import kotlin.math.sin
import kotlin.random.Random

/**
 * Les objets exposés, repris de la version iOS (Exhibits.swift) : mêmes tailles, mêmes inclinaisons, mêmes
 * mouvements. Leurs dimensions sont en hauteurs d'objet : un objet de taille 1 mesure à peu près 1 de haut.
 */
interface Exhibit {
    val id: String
    /** Le rayon que l'objet balaie en tournant, en hauteurs d'objet. */
    val spread: Float get() = 0.52f
    /** La hauteur de son milieu, celle qui est amenée sur le pli. */
    val middle: Float get() = 0.45f
    val stance: Float get() = 0.3f
    /** La hauteur que parcourt la coupe de l'apparition, en hauteurs d'objet. */
    val tall: Float get() = 1.05f

    /** Avance le mouvement de l'objet (une fois par image) ; `sound` joue un son de l'app. */
    fun animate(age: Float, sound: (String, Float) -> Unit) {}

    /** Dessine l'objet ; `age` : les secondes écoulées depuis qu'il est exposé. */
    fun draw(d: Painter, age: Float)
}

/** Ce qu'il faut pour dessiner un objet : la caméra, la place de l'objet, la lumière, et la coupe de l'apparition. */
class Painter(private val kit: Kit) {
    var viewProjection = Mat4()
    /** Du repère de l'objet (taille 1) vers le monde. */
    var stand = Mat4()
    var light = Vec3.ZERO
    var eye = Vec3.ZERO
    /** Rien n'est dessiné au-dessus de cette hauteur du monde ; la tranche de `band` mètres sous elle brille. */
    var cut = 10_000f
    var band = 0.001f
    /** L'éclat de l'objet qui se matérialise, de 0 à 1. */
    var presence = 1f

    private fun prepare(p: Program, model: Mat4) {
        p.use()
        p.set("uViewProjection", viewProjection)
        p.set("uModel", model)
        p.set("uCut", cut)
        p.set("uBand", band)
        p.set("uPresence", presence)
    }

    /** Une sphère de rayon 1 dans le repère `model`, avec une carte, ou d'une seule couleur si `map` vaut 0. */
    fun sphere(model: Mat4, map: Int, colour: Vec3 = Vec3(1f, 1f, 1f), glow: Vec3 = Vec3.ZERO, ambient: Float = 0.08f) {
        val p = kit.globe
        prepare(p, model)
        p.set("uLight", light)
        p.set("uAmbient", ambient)
        p.set("uExposure", EXPOSURE)
        p.set("uColour", colour)
        p.set("uGlow", glow)
        p.set("uUseMap", if (map != 0) 1f else 0f)
        p.set("uMap", 0)
        GLES30.glActiveTexture(GLES30.GL_TEXTURE0)
        GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, map)
        kit.sphere.draw()
    }

    /** Une géométrie quelconque d'une seule couleur, avec un peu de sa propre lumière (`glow`). */
    fun solid(model: Mat4, mesh: Mesh, colour: Vec3, glow: Vec3 = Vec3.ZERO) {
        val p = kit.globe
        prepare(p, model)
        p.set("uLight", light)
        p.set("uAmbient", 0.08f)
        p.set("uExposure", EXPOSURE)
        p.set("uColour", colour)
        p.set("uGlow", glow)
        p.set("uUseMap", 0f)
        mesh.draw()
    }

    /** Un liseré de lumière sur le bord d'une sphère de rayon 1 (une atmosphère). Il s'ajoute à l'image. */
    fun rim(model: Mat4, tint: Vec3, edge: Float) {
        val p = kit.rim
        GLES30.glEnable(GLES30.GL_BLEND)
        GLES30.glBlendFunc(GLES30.GL_ONE, GLES30.GL_ONE)
        GLES30.glDepthMask(false)
        prepare(p, model)
        p.set("uEye", eye)
        p.set("uTint", tint * RIM_POWER)
        p.set("uEdge", edge)
        kit.sphere.draw()
        GLES30.glDepthMask(true)
        GLES30.glDisable(GLES30.GL_BLEND)
    }

    /** Une couronne plate dans le plan y = 0 du repère `model`, un peu transparente, visible des deux côtés. */
    fun ring(model: Mat4, mesh: Mesh, colour: Vec3, alpha: Float) {
        val p = kit.flat
        GLES30.glEnable(GLES30.GL_BLEND)
        GLES30.glBlendFunc(GLES30.GL_SRC_ALPHA, GLES30.GL_ONE_MINUS_SRC_ALPHA)
        GLES30.glDepthMask(false)
        prepare(p, model)
        p.set("uLight", light)
        p.set("uColour", colour)
        p.set("uAlpha", alpha)
        mesh.draw()
        GLES30.glDepthMask(true)
        GLES30.glDisable(GLES30.GL_BLEND)
    }
}

/** Les programmes, les géométries et les cartes partagés par tous les objets. */
class Kit(val assets: AssetManager) {
    val globe = Program(Shaders.VERTEX, Shaders.GLOBE)
    val rim = Program(Shaders.VERTEX, Shaders.RIM)
    val flat = Program(Shaders.VERTEX, Shaders.FLAT)
    val sphere = Mesh.sphere(96)
    val earth = Textures.load(assets, "astre-terre.jpg")
    val moon = Textures.load(assets, "astre-lune.jpg")
    val mars = Textures.load(assets, "astre-mars.jpg")
    val jupiter = Textures.load(assets, "astre-jupiter.jpg")
    val saturn = bands(intArrayOf(0xE8C28A, 0xD9A066, 0xF2DDB0, 0xC98850, 0xEFD0A0, 0xB9744A), seed = 11)
    val saturnRings = listOf(
        Triple(Mesh.annulus(0.30f, 0.345f, 96), rgb(0x9A8A70), 0.9f),
        Triple(Mesh.annulus(0.355f, 0.42f, 96), rgb(0xB8A888), 0.8f),
        Triple(Mesh.annulus(0.43f, 0.47f, 96), rgb(0x7D6F5A), 0.6f),
    )

    /** L'image des faisceaux, comme Tex.beams sur iOS : 34 raies, chacune en trois épaisseurs aux bords doux. */
    val rays: Int = run {
        val w = 512
        val h = 256
        val light = FloatArray(w * h)
        val dice = Random(29)
        repeat(34) {
            val x = dice.nextFloat() * w
            val width = 5f + dice.nextFloat() * 22f
            val shine = 0.16f + 0.5f * dice.nextFloat()
            val reach = 0.55f + 0.45f * dice.nextFloat()
            for (shift in floatArrayOf(-w.toFloat(), 0f, w.toFloat())) {
                for ((part, share) in listOf(1f to 0.34f, 0.6f to 0.33f, 0.25f to 0.33f)) {
                    val from = (x + shift - width * part / 2).toInt().coerceAtLeast(0)
                    val to = (x + shift + width * part / 2).toInt().coerceAtMost(w - 1)
                    for (px in from..to) for (py in 0 until h) {
                        val t = (py.toFloat() / h) / reach
                        val along = when {
                            t >= 1f -> 0f
                            t < 0.5f -> 1f + (0.4f - 1f) * (t * 2f)
                            else -> 0.4f * (1f - (t - 0.5f) * 2f)
                        }
                        light[py * w + px] += shine * along * share
                    }
                }
            }
        }
        // La rangée 0 est le pied des faisceaux (vUv.y = 0).
        val pixels = IntArray(w * h) {
            val v = (light[it].coerceIn(0f, 1f) * 255f).toInt()
            (0xFF shl 24) or (v shl 16) or (v shl 8) or v
        }
        upload(Bitmap.createBitmap(pixels, w, h, Bitmap.Config.ARGB_8888), repeatS = true)
    }

    companion object {
        fun upload(bitmap: Bitmap, repeatS: Boolean): Int {
            val id = IntArray(1)
            GLES30.glGenTextures(1, id, 0)
            GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, id[0])
            GLUtils.texImage2D(GLES30.GL_TEXTURE_2D, 0, bitmap, 0)
            GLES30.glGenerateMipmap(GLES30.GL_TEXTURE_2D)
            GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_MIN_FILTER, GLES30.GL_LINEAR_MIPMAP_LINEAR)
            GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_MAG_FILTER, GLES30.GL_LINEAR)
            GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_WRAP_S, if (repeatS) GLES30.GL_REPEAT else GLES30.GL_CLAMP_TO_EDGE)
            GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_WRAP_T, GLES30.GL_CLAMP_TO_EDGE)
            bitmap.recycle()
            return id[0]
        }

        fun rgb(hex: Int) = Vec3(((hex shr 16) and 0xFF) / 255f, ((hex shr 8) and 0xFF) / 255f, (hex and 0xFF) / 255f)

        /** Des bandes de nuages pour une planète géante : des rangées de hauteurs et de couleurs tirées au sort. */
        fun bands(colours: IntArray, seed: Int): Int {
            val w = 512
            val h = 256
            val dice = Random(seed)
            val pixels = IntArray(w * h)
            var y = 0
            while (y < h) {
                val rows = 5 + dice.nextInt(22)
                val c = colours[dice.nextInt(colours.size)] or (0xFF shl 24)
                for (yy in y until minOf(h, y + rows)) for (x in 0 until w) pixels[yy * w + x] = c
                y += rows
            }
            return upload(Bitmap.createBitmap(pixels, w, h, Bitmap.Config.ARGB_8888), repeatS = true)
        }
    }
}

/** La force de la lumière sur les objets (un choix d'aspect, réglé à l'œil sur les captures iOS ; rien de mesuré). */
private const val EXPOSURE = 1.7f
/** L'éclat du liseré d'atmosphère. */
private const val RIM_POWER = 0.5f

/** La hauteur où flotte le centre d'un astre, en hauteurs d'objet. */
private const val AFLOAT = 0.5f

private fun floating(d: Painter, t: Float, bob: Float = 0.014f) =
    d.stand * Mat4.translation(Vec3(0f, AFLOAT + bob * sin(t * 0.8f), 0f))

class Earth(private val kit: Kit) : Exhibit {
    override val id = "earth"
    override fun draw(d: Painter, age: Float) {
        val float = floating(d, age)
        val axis = float * Mat4.rotationZ(0.409f)
        d.sphere(axis * Mat4.rotationY(age * 0.3f) * Mat4.scale(0.30f), kit.earth)
        val a = age * 0.42f + 0.9f
        d.sphere(
            float * Mat4.rotationX(0.09f) * Mat4.translation(Vec3(sin(a) * 0.43f, 0f, cos(a) * 0.43f)) *
                Mat4.rotationY(a) * Mat4.scale(0.082f),
            kit.moon,
        )
        d.rim(axis * Mat4.scale(0.307f), Kit.rgb(0x4FA8FF), 3f)
    }
}

class Moon(private val kit: Kit) : Exhibit {
    override val id = "moon"
    override fun draw(d: Painter, age: Float) {
        d.sphere(floating(d, age) * Mat4.rotationZ(0.117f) * Mat4.rotationY(age * 0.22f) * Mat4.scale(0.36f), kit.moon)
    }
}

class Mars(private val kit: Kit) : Exhibit {
    override val id = "mars"
    override fun draw(d: Painter, age: Float) {
        val float = floating(d, age)
        d.sphere(float * Mat4.rotationZ(0.44f) * Mat4.rotationY(age * 0.3f) * Mat4.scale(0.33f), kit.mars)
        val a = age * 1.1f
        val b = age * 0.5f + 2f
        d.sphere(float * Mat4.translation(Vec3(sin(a) * 0.40f, 0.02f * sin(a), cos(a) * 0.40f)) * Mat4.scale(0.016f), 0, Kit.rgb(0x8A8078))
        d.sphere(float * Mat4.translation(Vec3(sin(b) * 0.48f, -0.03f * sin(b), cos(b) * 0.48f)) * Mat4.scale(0.012f), 0, Kit.rgb(0x9A9088))
    }
}

class Jupiter(private val kit: Kit) : Exhibit {
    override val id = "jupiter"
    private val moons = listOf(
        floatArrayOf(0.016f, 0.41f, 1.3f, 0.3f) to 0xE8D27A,
        floatArrayOf(0.014f, 0.44f, 0.9f, 2.1f) to 0xD9CDB8,
        floatArrayOf(0.022f, 0.47f, 0.6f, 4.0f) to 0x9C8F80,
        floatArrayOf(0.020f, 0.50f, 0.4f, 5.2f) to 0x6E6358,
    )

    override fun draw(d: Painter, age: Float) {
        val float = floating(d, age)
        // Jupiter tourne si vite qu'il est aplati aux pôles.
        d.sphere(float * Mat4.rotationZ(0.054f) * Mat4.rotationY(age * 0.5f) * Mat4.scale(0.36f, 0.36f * 0.935f, 0.36f), kit.jupiter)
        for ((m, hex) in moons) {
            val a = age * m[2] + m[3]
            d.sphere(float * Mat4.translation(Vec3(sin(a) * m[1], 0f, cos(a) * m[1])) * Mat4.scale(m[0]), 0, Kit.rgb(hex))
        }
    }
}

class Saturn(private val kit: Kit) : Exhibit {
    override val id = "planet"
    override fun draw(d: Painter, age: Float) {
        val float = floating(d, age, 0.018f)
        // L'ordre d'Euler de SceneKit : roulis (z), puis lacet (y), puis tangage (x).
        val tilt = float * Mat4.rotationX(0.32f) * Mat4.rotationZ(0.22f)
        d.sphere(tilt * Mat4.rotationY(age * 0.35f) * Mat4.scale(0.24f), kit.saturn)
        val a = age * 0.9f
        val b = age * 0.55f + 2f
        d.sphere(float * Mat4.translation(Vec3(cos(a) * 0.40f, sin(a) * 0.10f, sin(a) * 0.40f)) * Mat4.scale(0.042f), 0, Kit.rgb(0xCFD3DA))
        d.sphere(
            float * Mat4.translation(Vec3(cos(b) * 0.36f, 0.2f * cos(b) + 0.05f, -sin(b) * 0.36f)) * Mat4.scale(0.028f), 0,
            Kit.rgb(0x9FC4E8), glow = Kit.rgb(0x3A6FA8) * 0.4f,
        )
        for ((mesh, colour, alpha) in kit.saturnRings) d.ring(tilt, mesh, colour, alpha)
    }
}

object Gallery {
    /** L'ordre de la galerie iOS, limité aux objets déjà portés. */
    val ids = listOf("earth", FESTIVE, "moon", "planet", "jupiter", "mars", "trex", "diplodocus")

    /** Le sapin des fêtes : c'est lui que projette la surprise de fin d'année. */
    const val FESTIVE = "festive"

    /** Du 1er décembre au 6 janvier (Festive.inSeason sur iOS). */
    fun inSeason(month: Int, day: Int) = month == 12 || (month == 1 && day <= 6)

    fun build(id: String, kit: Kit): Exhibit = when (id) {
        "moon" -> Moon(kit)
        "mars" -> Mars(kit)
        "jupiter" -> Jupiter(kit)
        "planet" -> Saturn(kit)
        FESTIVE -> FestiveTree()
        "trex", "diplodocus" -> com.padelup.foldholo.dino.DinoExhibit.build(id, kit) ?: Earth(kit)
        else -> Earth(kit)
    }
}
