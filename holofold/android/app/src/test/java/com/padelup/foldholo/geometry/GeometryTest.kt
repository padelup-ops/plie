package com.padelup.foldholo.geometry

import com.padelup.foldholo.fold.FoldReading
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.PI
import kotlin.math.abs

class GeometryTest {
    private val eps = 1e-4f

    private fun near(expected: Float, actual: Float, tol: Float = eps) = assertEquals(expected, actual, tol)

    @Test
    fun cornerScreensMeetAtTheHinge() {
        val rig = Rig.corner(0.07f, 0.08f, 0.08f, (PI / 2).toFloat())
        // Le haut du sol et le bas du mur sont la même arête : la charnière.
        near(0f, rig.floor.pc.z)
        near(0f, rig.wall.pa.z)
        near(0.08f, rig.wall.pc.y)
        // Les deux écrans regardent le spectateur : le sol vers le haut, le mur vers l'avant.
        near(1f, rig.floor.normal.y)
        near(1f, rig.wall.normal.z)
        assertTrue(rig.floor.isValid && rig.wall.isValid)
    }

    @Test
    fun centredEyeSeesASymmetricWindow() {
        val screen = Rig.corner(0.07f, 0.08f, 0.08f, (PI / 2).toFloat()).wall
        val f = FrustumCalculator.offAxis(screen, Vec3(0f, 0.04f, 0.5f), 0.02f, 6f)
        near(-f.left, f.right)
        near(-f.bottom, f.top)
        near(0.5f, f.distance)
        assertTrue(f.isValid)
    }

    @Test
    fun cornersOfTheScreenProjectToTheCornersOfTheImage() {
        val rig = Rig.corner(0.07f, 0.08f, 0.09f, 1.3f)
        val eye = Vec3(0.03f, 0.25f, 0.3f)
        for (screen in listOf(rig.wall, rig.floor)) {
            val a = ProjectionMatrixBuilder.project(screen.pa, screen, eye)
            val b = ProjectionMatrixBuilder.project(screen.pb, screen, eye)
            val c = ProjectionMatrixBuilder.project(screen.pc, screen, eye)
            val d = ProjectionMatrixBuilder.project(screen.pd, screen, eye)
            near(0f, a.first, 1e-3f); near(0f, a.second, 1e-3f)
            near(1f, b.first, 1e-3f); near(0f, b.second, 1e-3f)
            near(0f, c.first, 1e-3f); near(1f, c.second, 1e-3f)
            near(1f, d.first, 1e-3f); near(1f, d.second, 1e-3f)
        }
    }

    @Test
    fun aPointOnTheHingeIsDrawnAtTheSamePlaceOnBothHalves() {
        // Le milieu de la charnière appartient aux deux écrans : il tombe sur le bas du mur et le haut du sol.
        val rig = Rig.corner(0.07f, 0.08f, 0.08f, 1.4f)
        val eye = Vec3(-0.05f, 0.3f, 0.35f)
        val p = Vec3(0.01f, 0f, 0f)
        val onWall = ProjectionMatrixBuilder.project(p, rig.wall, eye)
        val onFloor = ProjectionMatrixBuilder.project(p, rig.floor, eye)
        near(onWall.first, onFloor.first, 1e-3f)
        near(0f, onWall.second, 1e-3f)
        near(1f, onFloor.second, 1e-3f)
    }

    @Test
    fun theObjectMiddleIsOnTheHinge() {
        val layout = Layout(width = 0.07f, wallHeight = 0.08f, floorDepth = 0.08f)
        val show = layout.cornerShow(spread = 0.52f, zoom = 1f, advance = 0f)
        // Le décor recule de anchor : le milieu de l'objet (anchor.y au-dessus du sol du décor) tombe en y = 0.
        near(show.size * Layout.CORNER_PIVOT, show.anchor.y)
        near(show.anchor.z, show.standDepth)
        assertTrue(show.size > 0f && show.size <= layout.wallHeight)
        assertTrue(show.haloRadius <= show.standDepth)
        // Le semis a un nombre entier de colonnes.
        val columns = layout.width / show.pitch
        near(Math.round(columns).toFloat(), columns, 1e-3f)
    }

    @Test
    fun zoomIsClamped() {
        val layout = Layout(width = 0.07f, wallHeight = 0.08f, floorDepth = 0.08f)
        val big = layout.cornerShow(0.52f, 10f, 0f).size
        val max = layout.cornerShow(0.52f, Layout.ZOOM_MAX, 0f).size
        near(max, big)
        val nan = layout.cornerShow(0.52f, Float.NaN, 0f).size
        near(layout.cornerShow(0.52f, 1f, 0f).size, nan)
    }

    @Test
    fun foldViewportsSplitExactlyAtTheFold() {
        val (wall, floor) = FoldSplit.viewports(1080, 2640, 1300, 1340)
        assertEquals(PixelRect(0, 2640 - 1300, 1080, 1300), wall)
        assertEquals(PixelRect(0, 0, 1080, 2640 - 1340), floor)
        // Rien ne se chevauche, et la charnière (40 pixels) n'appartient à aucune des deux zones.
        assertEquals(floor.y + floor.height + 40, wall.y)
    }

    @Test
    fun readingGivesMetresAndSaysWhatIsSupposed() {
        val fold = FoldReading.Fold(halfOpened = true, horizontal = true, top = 1320, bottom = 1320)
        val r = FoldReading(1080, 2640, fold, hingeDegrees = null, xdpi = 420f, ydpi = 420f)
        val l = r.layout()!!
        near(1080 / 420f * 0.0254f, l.width)
        near(1320 / 420f * 0.0254f, l.wallHeight)
        near(1320 / 420f * 0.0254f, l.floorDepth)
        assertFalse(r.liftMeasured)
        near(FoldReading.SUPPOSED_LIFT, l.lift)

        val measured = r.copy(hingeDegrees = 110f)
        assertTrue(measured.liftMeasured)
        near(Math.toRadians(70.0).toFloat(), measured.lift)
    }

    @Test
    fun noCornerWithoutAHalfOpenedHorizontalFold() {
        val flat = FoldReading.Fold(halfOpened = false, horizontal = true, top = 1320, bottom = 1320)
        assertNull(FoldReading(1080, 2640, flat, 180f, 420f, 420f).layout())
        val book = FoldReading.Fold(halfOpened = true, horizontal = false, top = 0, bottom = 2640)
        assertNull(FoldReading(1080, 2640, book, 90f, 420f, 420f).layout())
        assertNull(FoldReading(1080, 2640, null, null, 420f, 420f).layout())
    }

    @Test
    fun aMeasuredHingeAngleOverridesAFlatPosture() {
        // L'émulateur : pli décrit « à plat » par WindowManager, mais le capteur mesure 100°.
        val flat = FoldReading.Fold(halfOpened = false, horizontal = true, top = 1318, bottom = 1318)
        val r = FoldReading(1080, 2636, flat, 100f, 480f, 480f)
        assertTrue(r.cornerReady)
        assertTrue(r.postureFromHinge)
        assertNull(r.copy(hingeDegrees = 175f).layout())
        assertNull(r.copy(hingeDegrees = null).layout())
    }

    @Test
    fun matrixProductMatchesHandComputation() {
        val m = Mat4.translation(Vec3(1f, 2f, 3f)) * Mat4.scale(2f)
        val p = m.transform(Vec3(1f, 1f, 1f))
        near(3f, p[0]); near(4f, p[1]); near(5f, p[2]); near(1f, p[3])
        val r = Mat4.rotationY((PI / 2).toFloat()).transform(Vec3(1f, 0f, 0f))
        assertTrue(abs(r[0]) < eps)
        near(-1f, r[2])
    }
}
