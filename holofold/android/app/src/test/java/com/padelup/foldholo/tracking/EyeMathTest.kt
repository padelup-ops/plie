package com.padelup.foldholo.tracking

import com.padelup.foldholo.geometry.Vec3
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.PI

class EyeMathTest {
    private fun near(e: Float, a: Float, t: Float = 1e-4f) = assertEquals(e, a, t)

    @Test
    fun centredFaceIsStraightAheadAtTheEstimatedDistance() {
        // Focale de 500 pixels, yeux écartés de 100 pixels : 63 mm × 500 / 100 = 31,5 cm.
        val eye = EyeMath.eyeInCamera(270f to 240f, 370f to 240f, 640, 480, 500f)!!
        near(0f, eye.x)
        near(0f, eye.y)
        near(0.315f, eye.z)
    }

    @Test
    fun theImageIsNotMirrored() {
        // Un visage vu à droite dans l'image de la caméra avant est à gauche de l'écran ; vu en haut, il est en haut.
        val eye = EyeMath.eyeInCamera(400f to 100f, 500f to 100f, 640, 480, 500f)!!
        assertTrue(eye.x < 0f)
        assertTrue(eye.y > 0f)
        near(-(450f - 320f) / 500f * eye.z, eye.x)
    }

    @Test
    fun mergedEyesGiveNothing() {
        assertNull(EyeMath.eyeInCamera(10f to 10f, 10.5f to 10f, 640, 480, 500f))
    }

    @Test
    fun focalInPixelsUsesTheFullyCoveredSide() {
        val o = Optics(focalMm = 2.5f, sensorWidthMm = 4.0f, sensorHeightMm = 3.0f)
        near(2.5f * 640f / 4f, o.focalPixels(640, 480))
        // Une image 16:9 est une découpe d'un capteur 4:3 : la largeur reste entière.
        near(2.5f * 640f / 4f, o.focalPixels(640, 360))
    }

    @Test
    fun cameraOnAnUprightWallLooksStraightOut() {
        val pose = CameraPose.onWall((PI / 2).toFloat(), 0f, 0.07f)
        near(0.07f, pose.origin.y)
        val p = pose.point(Vec3(0f, 0f, 0.4f))
        near(0.07f, p.y)
        near(0.4f, p.z)
    }

    @Test
    fun cameraOnATiltedWallSeesAboveTheTable() {
        // Moitié relevée de 60° seulement : regarder droit devant la caméra, c'est monter vers le haut.
        val lift = (PI / 3).toFloat()
        val p = CameraPose.onWall(lift, 0f, 0.07f).point(Vec3(0f, 0f, 0.4f))
        assertTrue(p.y > 0.07f + 0.15f)
        assertTrue(p.z > 0f)
    }

    @Test
    fun filterSettlesOnAStillValue() {
        val f = OneEuroFilter()
        var v = 0f
        for (i in 0 until 200) v = f.step(1f, 1 / 30f)
        near(1f, v, 1e-3f)
    }
}
