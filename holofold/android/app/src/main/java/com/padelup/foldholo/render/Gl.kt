package com.padelup.foldholo.render

import android.content.res.AssetManager
import android.graphics.BitmapFactory
import android.opengl.GLES30
import android.opengl.GLUtils
import android.util.Log
import com.padelup.foldholo.geometry.Mat4
import com.padelup.foldholo.geometry.Vec3
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.nio.ShortBuffer
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/** Un programme de dessin OpenGL ES 3.0 et ses variables. */
class Program(vertex: String, fragment: String) {
    val id: Int = GLES30.glCreateProgram()
    private val locations = HashMap<String, Int>()

    init {
        GLES30.glAttachShader(id, compile(GLES30.GL_VERTEX_SHADER, vertex))
        GLES30.glAttachShader(id, compile(GLES30.GL_FRAGMENT_SHADER, fragment))
        GLES30.glBindAttribLocation(id, 0, "aPosition")
        GLES30.glBindAttribLocation(id, 1, "aNormal")
        GLES30.glBindAttribLocation(id, 2, "aUv")
        GLES30.glLinkProgram(id)
        val ok = IntArray(1)
        GLES30.glGetProgramiv(id, GLES30.GL_LINK_STATUS, ok, 0)
        check(ok[0] != 0) { "Programme refusé : " + GLES30.glGetProgramInfoLog(id) }
    }

    fun use() = GLES30.glUseProgram(id)

    private fun at(name: String) = locations.getOrPut(name) { GLES30.glGetUniformLocation(id, name) }

    fun set(name: String, m: Mat4) = GLES30.glUniformMatrix4fv(at(name), 1, false, m.m, 0)
    fun set(name: String, v: Vec3) = GLES30.glUniform3f(at(name), v.x, v.y, v.z)
    fun set(name: String, f: Float) = GLES30.glUniform1f(at(name), f)
    fun set(name: String, i: Int) = GLES30.glUniform1i(at(name), i)

    private fun compile(type: Int, source: String): Int {
        val shader = GLES30.glCreateShader(type)
        GLES30.glShaderSource(shader, source)
        GLES30.glCompileShader(shader)
        val ok = IntArray(1)
        GLES30.glGetShaderiv(shader, GLES30.GL_COMPILE_STATUS, ok, 0)
        check(ok[0] != 0) { "Programme de dessin refusé : " + GLES30.glGetShaderInfoLog(shader) }
        return shader
    }
}

/** Une géométrie : position (3), normale (3), coordonnées de texture (2), et des triangles. */
class Mesh(vertices: FloatArray, indices: ShortArray) {
    private val vao = IntArray(1)
    private val buffers = IntArray(2)
    private val count = indices.size

    init {
        GLES30.glGenVertexArrays(1, vao, 0)
        GLES30.glBindVertexArray(vao[0])
        GLES30.glGenBuffers(2, buffers, 0)
        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, buffers[0])
        GLES30.glBufferData(GLES30.GL_ARRAY_BUFFER, vertices.size * 4, floats(vertices), GLES30.GL_STATIC_DRAW)
        GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, buffers[1])
        GLES30.glBufferData(GLES30.GL_ELEMENT_ARRAY_BUFFER, indices.size * 2, shorts(indices), GLES30.GL_STATIC_DRAW)
        val stride = 8 * 4
        GLES30.glEnableVertexAttribArray(0)
        GLES30.glVertexAttribPointer(0, 3, GLES30.GL_FLOAT, false, stride, 0)
        GLES30.glEnableVertexAttribArray(1)
        GLES30.glVertexAttribPointer(1, 3, GLES30.GL_FLOAT, false, stride, 12)
        GLES30.glEnableVertexAttribArray(2)
        GLES30.glVertexAttribPointer(2, 2, GLES30.GL_FLOAT, false, stride, 24)
        GLES30.glBindVertexArray(0)
    }

    fun draw() {
        GLES30.glBindVertexArray(vao[0])
        GLES30.glDrawElements(GLES30.GL_TRIANGLES, count, GLES30.GL_UNSIGNED_SHORT, 0)
        GLES30.glBindVertexArray(0)
    }

    companion object {
        fun floats(a: FloatArray): FloatBuffer =
            ByteBuffer.allocateDirect(a.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer().put(a).also { it.position(0) }

        fun shorts(a: ShortArray): ShortBuffer =
            ByteBuffer.allocateDirect(a.size * 2).order(ByteOrder.nativeOrder()).asShortBuffer().put(a).also { it.position(0) }

        /** Une sphère de rayon 1, comme SCNSphere : u fait le tour, v va du pôle nord (0) au pôle sud (1). */
        fun sphere(segments: Int): Mesh {
            val rings = segments / 2
            val v = ArrayList<Float>()
            for (r in 0..rings) {
                val phi = PI * r / rings
                for (s in 0..segments) {
                    val theta = 2 * PI * s / segments
                    val x = (sin(phi) * sin(theta)).toFloat()
                    val y = cos(phi).toFloat()
                    val z = (sin(phi) * cos(theta)).toFloat()
                    v += listOf(x, y, z, x, y, z, s.toFloat() / segments, r.toFloat() / rings)
                }
            }
            val idx = ArrayList<Short>()
            val row = segments + 1
            for (r in 0 until rings) for (s in 0 until segments) {
                val a = r * row + s
                val b = a + row
                idx += listOf(a, b, a + 1, a + 1, b, b + 1).map { it.toShort() }
            }
            return Mesh(v.toFloatArray(), idx.toShortArray())
        }

        /** Construit une géométrie à partir de faces données sommet par sommet (position, normale), sans coordonnées de texture. */
        private class Builder {
            val v = ArrayList<Float>()
            val idx = ArrayList<Short>()
            fun vertex(p: Vec3, n: Vec3): Short {
                v += listOf(p.x, p.y, p.z, n.x, n.y, n.z, 0f, 0f)
                return (v.size / 8 - 1).toShort()
            }
            fun triangle(a: Short, b: Short, c: Short) { idx += listOf(a, b, c) }
            fun quad(a: Vec3, b: Vec3, c: Vec3, d: Vec3) {
                val n = ((b - a) cross (d - a)).normalized()
                val i = vertex(a, n); val j = vertex(b, n); val k = vertex(c, n); val l = vertex(d, n)
                triangle(i, j, k); triangle(i, k, l)
            }
            fun build() = Mesh(v.toFloatArray(), idx.toShortArray())
        }

        /** Un cône posé sur sa base, centré en hauteur, comme SCNCone (pointe en haut). */
        fun cone(radius: Float, height: Float, segments: Int = 48): Mesh {
            val b = Builder()
            val slope = kotlin.math.hypot(height, radius)
            for (i in 0 until segments) {
                val a0 = 2 * PI * i / segments
                val a1 = 2 * PI * (i + 1) / segments
                fun rim(a: Double) = Vec3((radius * sin(a)).toFloat(), -height / 2, (radius * cos(a)).toFloat())
                fun normal(a: Double) = Vec3((height / slope * sin(a)).toFloat(), radius / slope, (height / slope * cos(a)).toFloat())
                val am = (a0 + a1) / 2
                b.triangle(b.vertex(rim(a0), normal(a0)), b.vertex(rim(a1), normal(a1)), b.vertex(Vec3(0f, height / 2, 0f), normal(am)))
                val down = Vec3(0f, -1f, 0f)
                b.triangle(b.vertex(Vec3(0f, -height / 2, 0f), down), b.vertex(rim(a1), down), b.vertex(rim(a0), down))
            }
            return b.build()
        }

        /** Un cylindre debout, centré, comme SCNCylinder. */
        fun cylinder(radius: Float, height: Float, segments: Int = 32): Mesh {
            val b = Builder()
            for (i in 0 until segments) {
                val a0 = 2 * PI * i / segments
                val a1 = 2 * PI * (i + 1) / segments
                fun at(a: Double, y: Float) = Vec3((radius * sin(a)).toFloat(), y, (radius * cos(a)).toFloat())
                fun side(a: Double) = Vec3(sin(a).toFloat(), 0f, cos(a).toFloat())
                val p = b.vertex(at(a0, -height / 2), side(a0)); val q = b.vertex(at(a1, -height / 2), side(a1))
                val r = b.vertex(at(a1, height / 2), side(a1)); val t = b.vertex(at(a0, height / 2), side(a0))
                b.triangle(p, q, r); b.triangle(p, r, t)
                val up = Vec3(0f, 1f, 0f)
                b.triangle(b.vertex(Vec3(0f, height / 2, 0f), up), b.vertex(at(a0, height / 2), up), b.vertex(at(a1, height / 2), up))
                val down = Vec3(0f, -1f, 0f)
                b.triangle(b.vertex(Vec3(0f, -height / 2, 0f), down), b.vertex(at(a1, -height / 2), down), b.vertex(at(a0, -height / 2), down))
            }
            return b.build()
        }

        /** Une boîte centrée, comme SCNBox (sans chanfrein). */
        fun box(w: Float, h: Float, l: Float): Mesh {
            val b = Builder()
            val x = w / 2; val y = h / 2; val z = l / 2
            fun p(i: Float, j: Float, k: Float) = Vec3(i * x, j * y, k * z)
            b.quad(p(-1f, -1f, 1f), p(1f, -1f, 1f), p(1f, 1f, 1f), p(-1f, 1f, 1f))
            b.quad(p(1f, -1f, -1f), p(-1f, -1f, -1f), p(-1f, 1f, -1f), p(1f, 1f, -1f))
            b.quad(p(1f, -1f, 1f), p(1f, -1f, -1f), p(1f, 1f, -1f), p(1f, 1f, 1f))
            b.quad(p(-1f, -1f, -1f), p(-1f, -1f, 1f), p(-1f, 1f, 1f), p(-1f, 1f, -1f))
            b.quad(p(-1f, 1f, 1f), p(1f, 1f, 1f), p(1f, 1f, -1f), p(-1f, 1f, -1f))
            b.quad(p(-1f, -1f, -1f), p(1f, -1f, -1f), p(1f, -1f, 1f), p(-1f, -1f, 1f))
            return b.build()
        }

        /** Une étoile à cinq branches dans le plan x-y, épaisse de `depth` selon z et centrée (SCNShape extrudée). */
        fun star(outer: Float, inner: Float, depth: Float): Mesh {
            val b = Builder()
            val pts = (0 until 10).map {
                val a = it * PI / 5 + PI / 2
                val r = if (it % 2 == 0) outer else inner
                Vec3((cos(a) * r).toFloat(), (sin(a) * r).toFloat(), 0f)
            }
            val front = Vec3(0f, 0f, depth / 2)
            val back = Vec3(0f, 0f, -depth / 2)
            for (i in 0 until 10) {
                val a = pts[i]; val c = pts[(i + 1) % 10]
                b.triangle(b.vertex(front, Vec3(0f, 0f, 1f)), b.vertex(a + front, Vec3(0f, 0f, 1f)), b.vertex(c + front, Vec3(0f, 0f, 1f)))
                b.triangle(b.vertex(back, Vec3(0f, 0f, -1f)), b.vertex(c + back, Vec3(0f, 0f, -1f)), b.vertex(a + back, Vec3(0f, 0f, -1f)))
                b.quad(a + back, c + back, c + front, a + front)
            }
            return b.build()
        }

        /** Une couronne plate dans le plan y = 0, entre deux rayons. */
        fun annulus(inner: Float, outer: Float, segments: Int): Mesh {
            val v = ArrayList<Float>()
            val idx = ArrayList<Short>()
            for (i in 0..segments) {
                val a = 2 * PI * i / segments
                val x = sin(a).toFloat()
                val z = cos(a).toFloat()
                v += listOf(inner * x, 0f, inner * z, 0f, 1f, 0f, i.toFloat() / segments, 0f)
                v += listOf(outer * x, 0f, outer * z, 0f, 1f, 0f, i.toFloat() / segments, 1f)
                if (i > 0) idx += listOf(2 * i - 2, 2 * i, 2 * i + 1, 2 * i - 2, 2 * i + 1, 2 * i - 1).map { it.toShort() }
            }
            return Mesh(v.toFloatArray(), idx.toShortArray())
        }

        /** Un entonnoir ouvert, de rayon `bottom` en y = 0 à `top` en y = `height` (Shape.funnel sur iOS). */
        fun funnel(bottom: Float, top: Float, height: Float, segments: Int = 64): Mesh {
            val v = ArrayList<Float>()
            val idx = ArrayList<Short>()
            val len = kotlin.math.hypot(height, bottom - top)
            val sx = height / len
            val sy = (bottom - top) / len
            for (i in 0..segments) {
                val a = 2 * PI * i / segments
                val x = sin(a).toFloat()
                val z = cos(a).toFloat()
                val u = i.toFloat() / segments
                v += listOf(bottom * x, 0f, bottom * z, sx * x, sy, sx * z, u, 0f)
                v += listOf(top * x, height, top * z, sx * x, sy, sx * z, u, 1f)
                if (i > 0) idx += listOf(2 * i - 2, 2 * i, 2 * i + 1, 2 * i - 2, 2 * i + 1, 2 * i - 1).map { it.toShort() }
            }
            return Mesh(v.toFloatArray(), idx.toShortArray())
        }

        /**
         * Un quadrilatère par ses quatre coins, dans l'ordre du tour. `plane` donne pour chaque coin ses coordonnées
         * dans le plan, en mètres (elles servent au semis de points).
         */
        fun quad(corners: List<Vec3>, plane: List<Pair<Float, Float>>): Mesh {
            val n = ((corners[1] - corners[0]) cross (corners[3] - corners[0])).normalized()
            val v = ArrayList<Float>()
            for (i in 0 until 4) {
                val p = corners[i]
                v += listOf(p.x, p.y, p.z, n.x, n.y, n.z, plane[i].first, plane[i].second)
            }
            return Mesh(v.toFloatArray(), shortArrayOf(0, 1, 2, 0, 2, 3))
        }
    }
}

object Textures {
    /** Une image des ressources, avec ses mipmaps. 0 si elle manque. */
    fun load(assets: AssetManager, name: String): Int {
        val bitmap = try {
            assets.open(name).use { BitmapFactory.decodeStream(it) }
        } catch (e: java.io.IOException) {
            Log.w("FoldHolo", "Image absente : $name", e)
            null
        } ?: return 0
        val id = IntArray(1)
        GLES30.glGenTextures(1, id, 0)
        GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, id[0])
        GLUtils.texImage2D(GLES30.GL_TEXTURE_2D, 0, bitmap, 0)
        GLES30.glGenerateMipmap(GLES30.GL_TEXTURE_2D)
        GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_MIN_FILTER, GLES30.GL_LINEAR_MIPMAP_LINEAR)
        GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_MAG_FILTER, GLES30.GL_LINEAR)
        GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_WRAP_S, GLES30.GL_REPEAT)
        GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_WRAP_T, GLES30.GL_CLAMP_TO_EDGE)
        bitmap.recycle()
        return id[0]
    }
}
