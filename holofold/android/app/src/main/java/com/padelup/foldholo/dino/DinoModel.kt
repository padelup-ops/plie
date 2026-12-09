package com.padelup.foldholo.dino

import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.acos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Un dinosaure tel qu'il est écrit dans son fichier « .dino », le même que sur iOS (Dinosaurs.swift) : le maillage au
 * repos, le poids de chaque os sur chaque sommet, et pour chaque animation la place de chaque os à chaque image.
 * Rien n'est simulé : c'est l'animation de l'auteur (modèles CC0 de Quaternius), rejouée os par os.
 */
class DinoModel private constructor(
    val vertexCount: Int,
    val triangleCount: Int,
    val boneCount: Int,
    val framesPerSecond: Float,
    /** La hauteur au repos, puis le point le plus bas et le plus haut atteints pendant les animations. */
    val height: Float,
    val low: Float,
    val high: Float,
    val paints: List<Paint>,
    val positions: FloatArray,
    val normals: FloatArray,
    val joints: ShortArray,
    val weights: FloatArray,
    val indices: ShortArray,
    /** Une matrice par os, rangée par colonnes. */
    val inverseBind: List<FloatArray>,
    val clips: List<Clip>,
) {
    data class Paint(val rgb: Int, val first: Int, val count: Int)

    /** Un repère sonore : `kind` 0 la voix de l'animal, 1 un choc au sol. */
    data class Cue(val time: Float, val kind: Int)

    class Clip(val name: String, val frames: Int, val cues: List<Cue>, val poses: FloatArray)

    /** La place d'un os à un instant : sa position, son orientation (x, y, z, w) et son échelle. */
    data class Pose(
        val px: Float, val py: Float, val pz: Float,
        val qx: Float, val qy: Float, val qz: Float, val qw: Float,
        val sx: Float, val sy: Float, val sz: Float,
    ) {
        /** La matrice de l'os, rangée par colonnes : rotation, puis échelle par colonne, puis déplacement. */
        fun matrix(): FloatArray {
            val xx = qx * qx; val yy = qy * qy; val zz = qz * qz
            val xy = qx * qy; val xz = qx * qz; val yz = qy * qz
            val wx = qw * qx; val wy = qw * qy; val wz = qw * qz
            return floatArrayOf(
                (1 - 2 * (yy + zz)) * sx, 2 * (xy + wz) * sx, 2 * (xz - wy) * sx, 0f,
                2 * (xy - wz) * sy, (1 - 2 * (xx + zz)) * sy, 2 * (yz + wx) * sy, 0f,
                2 * (xz + wy) * sz, 2 * (yz - wx) * sz, (1 - 2 * (xx + yy)) * sz, 0f,
                px, py, pz, 1f,
            )
        }

        /** Entre deux poses : `share` vaut 0 pour celle-ci, 1 pour l'autre (interpolation sphérique de l'orientation). */
        fun mixed(o: Pose, share: Float): Pose {
            var dot = qx * o.qx + qy * o.qy + qz * o.qz + qw * o.qw
            var ox = o.qx; var oy = o.qy; var oz = o.qz; var ow = o.qw
            if (dot < 0f) { dot = -dot; ox = -ox; oy = -oy; oz = -oz; ow = -ow }
            val a: Float
            val b: Float
            if (dot > 0.9995f) {
                a = 1f - share
                b = share
            } else {
                val theta = acos(min(1f, dot))
                val s = sin(theta)
                a = sin((1f - share) * theta) / s
                b = sin(share * theta) / s
            }
            var rx = qx * a + ox * b; var ry = qy * a + oy * b; var rz = qz * a + oz * b; var rw = qw * a + ow * b
            val n = sqrt(rx * rx + ry * ry + rz * rz + rw * rw)
            rx /= n; ry /= n; rz /= n; rw /= n
            fun lerp(u: Float, v: Float) = u + (v - u) * share
            return Pose(lerp(px, o.px), lerp(py, o.py), lerp(pz, o.pz), rx, ry, rz, rw, lerp(sx, o.sx), lerp(sy, o.sy), lerp(sz, o.sz))
        }
    }

    /** La durée d'une animation : sa première et sa dernière image sont la même pose. */
    fun length(clip: Int): Float = max(1, clips[clip].frames - 1) / framesPerSecond

    /** La pose d'un os à `time` secondes du début d'une animation. */
    fun pose(clip: Int, bone: Int, time: Float): Pose {
        val c = clips[clip]
        val exact = max(0f, min((c.frames - 1).toFloat(), time * framesPerSecond))
        val first = exact.toInt()
        val second = min(c.frames - 1, first + 1)
        fun read(frame: Int): Pose {
            val k = (frame * boneCount + bone) * 10
            val p = c.poses
            return Pose(p[k], p[k + 1], p[k + 2], p[k + 3], p[k + 4], p[k + 5], p[k + 6], p[k + 7], p[k + 8], p[k + 9])
        }
        return if (first == second) read(first) else read(first).mixed(read(second), exact - first)
    }

    fun poses(clip: Int, time: Float): List<Pose> = (0 until boneCount).map { pose(clip, it, time) }

    /** Où se trouve un sommet quand les os sont placés ainsi (pour les vérifications ; le dessin le fait sur la carte graphique). */
    fun skinned(vertex: Int, bones: List<FloatArray>): FloatArray {
        val out = FloatArray(3)
        val x = positions[vertex * 3]; val y = positions[vertex * 3 + 1]; val z = positions[vertex * 3 + 2]
        for (k in 0 until 4) {
            val w = weights[vertex * 4 + k]
            if (w <= 0f) continue
            val b = joints[vertex * 4 + k].toInt() and 0xFFFF
            val local = apply(inverseBind[b], x, y, z)
            val world = apply(bones[b], local[0], local[1], local[2])
            for (i in 0 until 3) out[i] += world[i] * w
        }
        return out
    }

    companion object {
        private fun apply(m: FloatArray, x: Float, y: Float, z: Float) = floatArrayOf(
            m[0] * x + m[4] * y + m[8] * z + m[12],
            m[1] * x + m[5] * y + m[9] * z + m[13],
            m[2] * x + m[6] * y + m[10] * z + m[14],
        )

        /** Lit un fichier « .dino ». Chaque longueur est vérifiée ; un fichier tronqué ou incohérent est refusé en entier. */
        fun read(bytes: ByteArray): DinoModel? = try {
            parse(ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN))
        } catch (e: java.nio.BufferUnderflowException) {
            null
        } catch (e: IllegalArgumentException) {
            null
        }

        private fun parse(b: ByteBuffer): DinoModel? {
            val magic = ByteArray(4).also { b.get(it) }
            if (String(magic, Charsets.US_ASCII) != "DINO" || b.int != 1) return null
            val vertices = b.int
            val triangles = b.int
            val bones = b.int
            val materials = b.int
            val clipCount = b.int
            val fps = b.float
            val height = b.float
            val low = b.float
            val high = b.float
            if (vertices !in 1..65535 || triangles !in 1..200_000 || bones !in 1..255 || materials !in 1..64 ||
                clipCount !in 1..32 || !(fps > 0f)
            ) return null
            val paints = ArrayList<Paint>()
            repeat(materials) {
                val r = b.get().toInt() and 0xFF
                val g = b.get().toInt() and 0xFF
                val bl = b.get().toInt() and 0xFF
                b.get()
                val first = b.int
                val count = b.int
                if (count <= 0 || first < 0 || first + count > triangles) return null
                paints += Paint((r shl 16) or (g shl 8) or bl, first, count)
            }
            val positions = FloatArray(vertices * 3).also { b.asFloatBuffer().get(it); b.position(b.position() + it.size * 4) }
            val normals = FloatArray(vertices * 3).also { b.asFloatBuffer().get(it); b.position(b.position() + it.size * 4) }
            val joints = ShortArray(vertices * 4).also { b.asShortBuffer().get(it); b.position(b.position() + it.size * 2) }
            val weights = FloatArray(vertices * 4).also { b.asFloatBuffer().get(it); b.position(b.position() + it.size * 4) }
            val indices = ShortArray(triangles * 3).also { b.asShortBuffer().get(it); b.position(b.position() + it.size * 2) }
            if ((triangles * 3) % 2 == 1) b.position(b.position() + 2)
            if (joints.any { (it.toInt() and 0xFFFF) >= bones } || indices.any { (it.toInt() and 0xFFFF) >= vertices }) return null
            val inverse = (0 until bones).map { FloatArray(16).also { m -> b.asFloatBuffer().get(m); b.position(b.position() + 64) } }
            val clips = ArrayList<Clip>()
            repeat(clipCount) {
                val length = b.int
                if (length !in 0..64) return null
                val label = ByteArray(length).also { b.get(it) }
                val frames = b.int
                val cueCount = b.int
                if (frames !in 1..10_000 || cueCount !in 0..64) return null
                val cues = (0 until cueCount).map { Cue(b.float, b.int) }
                val poses = FloatArray(frames * bones * 10).also { b.asFloatBuffer().get(it); b.position(b.position() + it.size * 4) }
                if (poses.any { !it.isFinite() }) return null
                val name = String(label.takeWhile { it != 0.toByte() }.toByteArray(), Charsets.UTF_8)
                clips += Clip(name, frames, cues, poses)
            }
            return DinoModel(
                vertices, triangles, bones, fps, height, low, high, paints, positions, normals, joints, weights, indices,
                inverse, clips,
            )
        }
    }
}

/** Ce que fait l'animal, en boucle : il attend, donne de la voix, attend, saute (DinoScript sur iOS). */
class DinoScript(private val model: DinoModel, order: List<String> = listOf("Idle", "Attack", "Idle", "Jump"), fade: Float = 0.18f) {
    data class Step(val clip: Int, val start: Float, val length: Float)
    data class Mark(val time: Float, val kind: Int)

    val fade = max(0.01f, fade)
    val steps = ArrayList<Step>()
    val marks = ArrayList<Mark>()
    var period = 0f
        private set

    init {
        for (name in order) {
            val clip = model.clips.indexOfFirst { it.name == name }
            if (clip < 0) continue
            val length = model.length(clip)
            for (cue in model.clips[clip].cues) if (cue.time >= 0f && cue.time < length) marks += Mark(period + cue.time, cue.kind)
            steps += Step(clip, period, length)
            period += length
        }
    }

    /** Où en est le numéro à `time` secondes : quelle étape, et depuis combien de temps. */
    fun place(time: Float): Pair<Int, Float> {
        if (period <= 0f || !time.isFinite()) return 0 to 0f
        var u = time % period
        if (u < 0f) u += period
        val index = steps.indexOfLast { it.start <= u }.coerceAtLeast(0)
        return index to (u - steps[index].start)
    }

    /** Tous les os à `time` secondes ; au début d'une étape, la pose glisse depuis la fin de la précédente. */
    fun poses(time: Float): List<DinoModel.Pose> {
        if (steps.isEmpty()) return emptyList()
        val (index, local) = place(time)
        val now = model.poses(steps[index].clip, local)
        if (local >= fade || steps.size < 2) return now
        val before = steps[(index + steps.size - 1) % steps.size]
        val end = model.poses(before.clip, before.length)
        val x = local / fade
        val share = x * x * (3f - 2f * x)
        return end.zip(now) { a, b -> a.mixed(b, share) }
    }

    /** Les repères sonores franchis entre deux instants, `after` exclu et `upTo` compris. */
    fun crossed(after: Float, upTo: Float): List<Mark> {
        if (period <= 0f || upTo <= after || !after.isFinite() || !upTo.isFinite()) return emptyList()
        val found = ArrayList<Mark>()
        var turn = kotlin.math.floor(after / period)
        while (turn * period <= upTo) {
            for (m in marks) {
                val at = turn * period + m.time
                if (at > after && at <= upTo) found += Mark(at, m.kind)
            }
            turn += 1f
        }
        return found.sortedBy { it.time }
    }
}

/** Un son ne part que si le temps avance d'une image à l'autre : après une pause, rien n'est rattrapé. */
class CueTracker {
    private var last: Float? = null

    fun advance(time: Float, script: DinoScript): List<DinoScript.Mark> {
        val previous = last
        last = time
        if (previous == null || time <= previous || time - previous > LONGEST) return emptyList()
        return script.crossed(previous, time)
    }

    companion object {
        const val LONGEST = 0.25f
    }
}
