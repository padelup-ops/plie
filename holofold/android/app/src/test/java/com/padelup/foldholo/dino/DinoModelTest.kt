package com.padelup.foldholo.dino

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** Lit les vrais fichiers de l'app iOS (holofold/Holofold/Dinos), ceux que l'APK embarque. */
class DinoModelTest {
    private fun load(name: String): DinoModel {
        val bytes = File("../../Holofold/Dinos/$name.dino").readBytes()
        return assertNotNull(DinoModel.read(bytes)).let { DinoModel.read(bytes)!! }
    }

    @Test
    fun trexIsReadWhole() {
        val m = load("trex")
        assertEquals(3432, m.vertexCount)
        assertEquals(1820, m.triangleCount)
        assertEquals(29, m.boneCount)
        assertEquals(5, m.paints.size)
        assertEquals(3, m.clips.size)
        assertTrue(m.clips.map { it.name }.containsAll(listOf("Idle", "Attack", "Jump")))
        assertEquals(m.triangleCount, m.paints.sumOf { it.count })
    }

    @Test
    fun diplodocusIsReadWhole() {
        val m = load("diplodocus")
        assertEquals(2870, m.vertexCount)
        assertEquals(1442, m.triangleCount)
        assertEquals(29, m.boneCount)
        assertEquals(2, m.paints.size)
    }

    @Test
    fun bothModelsFitTheBonesTheShaderReceives() {
        for (name in listOf("trex", "diplodocus")) assertTrue(load(name).boneCount <= DinoExhibit.MAX_BONES)
    }

    @Test
    fun aTruncatedFileIsRefused() {
        val bytes = File("../../Holofold/Dinos/trex.dino").readBytes()
        assertNull(DinoModel.read(bytes.copyOf(bytes.size - 10)))
        assertNull(DinoModel.read(bytes.copyOf(40)))
        val wrong = bytes.copyOf().also { it[0] = 'X'.code.toByte() }
        assertNull(DinoModel.read(wrong))
    }

    @Test
    fun theActLoopsAndCallsOut() {
        val m = load("trex")
        val act = DinoScript(m)
        assertEquals(4, act.steps.size)
        assertTrue(act.period > 0f)
        assertTrue(act.marks.any { it.kind == 0 })
        // Un tour complet franchit chaque repère une fois.
        assertEquals(act.marks.size, act.crossed(0.001f, act.period + 0.001f).size)
        // Au début d'une étape, la pose part de la fin de la précédente.
        val (step, local) = act.place(act.steps[1].start)
        assertEquals(1, step)
        assertEquals(0f, local, 1e-4f)
        assertEquals(m.boneCount, act.poses(act.steps[1].start).size)
    }

    @Test
    fun aPoseMixedWithItselfIsUnchanged() {
        val m = load("trex")
        val p = m.pose(0, 3, 0.4f)
        val q = p.mixed(p, 0.37f)
        assertEquals(p.qw, q.qw, 1e-5f)
        assertEquals(p.px, q.px, 1e-6f)
    }

    @Test
    fun skinningStaysInTheModelBounds() {
        val m = load("trex")
        val act = DinoScript(m)
        for (t in listOf(0f, 1.3f, act.period * 0.6f)) {
            val bones = act.poses(t).map { it.matrix() }
            for (v in 0 until m.vertexCount step 97) {
                val p = m.skinned(v, bones)
                assertTrue("y=${p[1]}", p[1] >= m.low - 0.06f && p[1] <= m.high + 0.06f)
                assertTrue(kotlin.math.hypot(p[0], p[2]) <= 1.06f)
            }
        }
    }

    @Test
    fun cuesDoNotCatchUpAfterAPause() {
        val act = DinoScript(load("trex"))
        val t = CueTracker()
        t.advance(0f, act)
        assertTrue(t.advance(act.period * 3f, act).isEmpty())
    }
}
