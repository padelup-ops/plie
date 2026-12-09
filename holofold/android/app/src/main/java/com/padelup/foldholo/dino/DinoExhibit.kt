package com.padelup.foldholo.dino

import android.opengl.GLES30
import android.util.Log
import com.padelup.foldholo.geometry.Mat4
import com.padelup.foldholo.geometry.Vec3
import com.padelup.foldholo.render.Exhibit
import com.padelup.foldholo.render.Kit
import com.padelup.foldholo.render.Mesh
import com.padelup.foldholo.render.Painter
import com.padelup.foldholo.render.Program
import com.padelup.foldholo.render.Shaders

/** Un dinosaure exposé : son modèle, son numéro, son corps sur la carte graphique, et ses sons (Dinosaurs.swift). */
class DinoExhibit private constructor(
    override val id: String,
    private val kind: Kind,
    private val model: DinoModel,
) : Exhibit {
    data class Kind(
        val file: String,
        val voice: String,
        /** Le volume du choc au sol : l'animal le plus lourd frappe le plus fort. */
        val thud: Float,
        /** Le temps d'un passage d'une animation à la suivante. */
        val fade: Float,
        /** La force de ses lampes, et la part de sa propre couleur qu'il garde dans l'ombre. */
        val light: Float,
        val glow: Float,
    )

    private val script = DinoScript(model, fade = kind.fade)
    private val cues = CueTracker()
    private val program = Program(Shaders.DINO_VERTEX, Shaders.DINO)
    private val body = Body(model)
    private val bones = FloatArray(MAX_BONES * 16)

    override val spread = RADIUS + 0.04f
    override val middle = model.height * RADIUS / 2f
    override val stance = STANCE
    override val tall = (model.high * RADIUS * 1.04f).coerceIn(1.05f, 2.5f)

    init {
        place(0f)
    }

    /** Place chaque os : sa pose, ramenée depuis la pose de repos du maillage. */
    private fun place(age: Float) {
        val poses = script.poses(age)
        for ((b, pose) in poses.withIndex()) {
            if (b >= MAX_BONES) break
            val m = Mat4(pose.matrix()) * Mat4(model.inverseBind[b])
            System.arraycopy(m.m, 0, bones, b * 16, 16)
        }
    }

    override fun animate(age: Float, sound: (String, Float) -> Unit) {
        place(age)
        for (mark in cues.advance(age, script)) {
            if (mark.kind == 0) sound(kind.voice, 1f) else sound("dino-step", kind.thud)
        }
    }

    override fun draw(d: Painter, age: Float) {
        // L'animal mesure RADIUS de rayon ; il part de trois quarts.
        val model = d.stand * Mat4.scale(RADIUS) * Mat4.rotationY(-0.6f)
        program.use()
        program.set("uViewProjection", d.viewProjection)
        program.set("uModel", model)
        program.set("uCut", d.cut)
        program.set("uBand", d.band)
        program.set("uPresence", d.presence)
        program.set("uLight", d.light)
        program.set("uEye", d.eye)
        program.set("uExposure", 1.7f)
        program.set("uLamps", kind.light)
        program.set("uGlowShare", kind.glow)
        // Les deux lampes de l'animal, haut placées, loin devant et loin derrière lui ; elles tournent avec lui.
        program.set("uLampFront", point(model, Vec3(0f, 1f / RADIUS, 1.5f / RADIUS)))
        program.set("uLampBack", point(model, Vec3(0f, 1f / RADIUS, -1.5f / RADIUS)))
        GLES30.glUniformMatrix4fv(GLES30.glGetUniformLocation(program.id, "uBones"), MAX_BONES, false, bones, 0)
        body.draw { rgb ->
            program.set("uColour", Vec3(((rgb shr 16) and 0xFF) / 255f, ((rgb shr 8) and 0xFF) / 255f, (rgb and 0xFF) / 255f))
        }
    }

    private fun point(m: Mat4, p: Vec3) = m.transform(p).let { Vec3(it[0], it[1], it[2]) }

    /** Le maillage au repos sur la carte graphique : positions, normales, os (entiers) et poids, une matière par plage. */
    private class Body(private val model: DinoModel) {
        private val vao = IntArray(1)
        private val buffers = IntArray(6)

        init {
            GLES30.glGenVertexArrays(1, vao, 0)
            GLES30.glBindVertexArray(vao[0])
            GLES30.glGenBuffers(6, buffers, 0)
            fun floats(slot: Int, location: Int, data: FloatArray, size: Int) {
                GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, buffers[slot])
                GLES30.glBufferData(GLES30.GL_ARRAY_BUFFER, data.size * 4, Mesh.floats(data), GLES30.GL_STATIC_DRAW)
                GLES30.glEnableVertexAttribArray(location)
                GLES30.glVertexAttribPointer(location, size, GLES30.GL_FLOAT, false, 0, 0)
            }
            floats(0, 0, model.positions, 3)
            floats(1, 1, model.normals, 3)
            GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, buffers[2])
            GLES30.glBufferData(GLES30.GL_ARRAY_BUFFER, model.joints.size * 2, Mesh.shorts(model.joints), GLES30.GL_STATIC_DRAW)
            GLES30.glEnableVertexAttribArray(3)
            GLES30.glVertexAttribIPointer(3, 4, GLES30.GL_UNSIGNED_SHORT, 0, 0)
            floats(3, 4, model.weights, 4)
            GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, buffers[4])
            GLES30.glBufferData(GLES30.GL_ELEMENT_ARRAY_BUFFER, model.indices.size * 2, Mesh.shorts(model.indices), GLES30.GL_STATIC_DRAW)
            GLES30.glBindVertexArray(0)
        }

        fun draw(paint: (Int) -> Unit) {
            GLES30.glBindVertexArray(vao[0])
            for (p in model.paints) {
                paint(p.rgb)
                GLES30.glDrawElements(GLES30.GL_TRIANGLES, p.count * 3, GLES30.GL_UNSIGNED_SHORT, p.first * 6)
            }
            GLES30.glBindVertexArray(0)
        }
    }

    companion object {
        /** La taille de l'animal : son plus grand rayon, en hauteurs d'objet. */
        const val RADIUS = 0.58f
        /** Le rayon de ses appuis au sol, en hauteurs d'objet. */
        const val STANCE = 0.12f
        /**
         * Le nombre d'os que le programme de sommets reçoit. 32 matrices occupent 128 des 256 vecteurs que garantit
         * OpenGL ES 3.0 ; 64 les dépassaient (refus constaté sur l'émulateur). Les deux modèles en ont 29.
         */
        const val MAX_BONES = 32

        private val kinds = mapOf(
            "trex" to Kind("trex", "trex-roar", thud = 0.8f, fade = 0.18f, light = 0.75f, glow = 0.22f),
            "diplodocus" to Kind("diplodocus", "diplodocus-call", thud = 1f, fade = 0.35f, light = 0.45f, glow = 0.14f),
        )
        private val loaded = HashMap<String, DinoModel>()

        /** Le dinosaure `id`, lu une fois dans les ressources ; `null` si le fichier manque ou est refusé. */
        fun build(id: String, kit: Kit): DinoExhibit? {
            val kind = kinds[id] ?: return null
            val model = synchronized(loaded) {
                loaded[id] ?: run {
                    val bytes = try {
                        kit.assets.open("${kind.file}.dino").use { it.readBytes() }
                    } catch (e: java.io.IOException) {
                        Log.w("FoldHolo", "Modèle absent : ${kind.file}", e)
                        null
                    } ?: return null
                    DinoModel.read(bytes)?.takeIf {
                        (it.boneCount <= MAX_BONES).also { fits -> if (!fits) Log.w("FoldHolo", "Trop d'os : ${it.boneCount}") }
                    }?.also { loaded[id] = it }
                }
            } ?: return null
            return DinoExhibit(id, kind, model)
        }
    }
}
