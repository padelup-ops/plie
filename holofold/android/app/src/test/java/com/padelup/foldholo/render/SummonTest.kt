package com.padelup.foldholo.render

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class SummonTest {
    @Test
    fun riseTakesItsTimeBothWays() {
        assertEquals(0f, Summon.rise(0f, 0f, true), 1e-6f)
        assertEquals(1f, Summon.rise(0f, Summon.RISE_TIME, true), 1e-6f)
        assertEquals(0f, Summon.rise(1f, Summon.FALL_TIME, false), 1e-6f)
        // Renvoyé à mi-chemin, il repart d'où il en était.
        assertEquals(0.5f - 0.1f / Summon.FALL_TIME, Summon.rise(0.5f, 0.1f, false), 1e-5f)
    }

    @Test
    fun beamsComeFirstThenTheObjectFromTheBottom() {
        assertEquals(1f, Summon.beams(0.2f), 1e-6f)
        assertEquals(0f, Summon.reveal(0.16f), 1e-6f)
        assertTrue(Summon.beams(0.16f) > 0.85f)
        assertEquals(1f, Summon.reveal(1f), 1e-6f)
    }

    @Test
    fun presenceSettlesAfterSevenTenths() {
        assertEquals(1f, Summon.presence(0.7f), 0f)
        assertTrue(Summon.presence(0.05f) < 0.2f)
    }
}
