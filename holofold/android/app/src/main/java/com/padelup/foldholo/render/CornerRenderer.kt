package com.padelup.foldholo.render

import android.content.res.AssetManager
import android.opengl.GLES30
import android.opengl.GLSurfaceView
import android.os.SystemClock
import com.padelup.foldholo.geometry.CornerShow
import com.padelup.foldholo.geometry.EyeView
import com.padelup.foldholo.geometry.FoldSplit
import com.padelup.foldholo.geometry.Layout
import com.padelup.foldholo.geometry.Mat4
import com.padelup.foldholo.geometry.PixelRect
import com.padelup.foldholo.geometry.ProjectionMatrixBuilder
import com.padelup.foldholo.geometry.Rig
import com.padelup.foldholo.geometry.Vec3
import com.padelup.foldholo.tracking.ease
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.opengles.GL10
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.sin

/**
 * Le coin plié : la moitié du haut (le mur) et celle du bas (le sol) sont deux écrans distincts, chacun avec sa propre
 * projection hors axe depuis le même œil. Elles se dessinent dans deux zones séparées exactement au pli.
 *
 * Ce n'est pas de la stéréoscopie : les deux yeux voient la même image. Le relief vient de la perspective qui suit la
 * tête (quand un visage est suivi) et de la continuité du décor d'une moitié à l'autre.
 */
class CornerRenderer(private val assets: AssetManager) : GLSurfaceView.Renderer {
    /** Ce que le rendu doit montrer ; écrit par l'interface, lu à chaque image. */
    data class Frame(
        val layout: Layout,
        /** En pixels depuis le haut de la zone de dessin : fin du mur, début du sol. */
        val wallBottom: Int,
        val floorTop: Int,
        val zoom: Float = 1f,
    )

    @Volatile var frame: Frame? = null

    /** L'œil suivi, dans le monde ; `null` : aucun visage, l'œil revient doucement à sa place de repos. */
    @Volatile var trackedEye: Vec3? = null

    /** L'œil réellement utilisé pour la dernière image. */
    @Volatile var shownEye: Vec3? = null
        private set

    /** L'écart moyen entre deux images dessinées, en millisecondes, mesuré ici (moyenne glissante). 0 : pas encore mesuré. */
    @Volatile var frameInterval: Float = 0f
        private set
    private var lastFrameAt = 0L

    private lateinit var room: Program
    private lateinit var halo: Program
    private lateinit var globe: Program
    private lateinit var rim: Program
    private lateinit var sphere: Mesh
    private var earthMap = 0
    private var moonMap = 0
    private var width = 1
    private var height = 1
    private val start = SystemClock.elapsedRealtime()

    private data class RoomKey(val layout: Layout, val zoom: Float)
    private var builtFor: RoomKey? = null
    private var wallMesh: Mesh? = null
    private var floorMesh: Mesh? = null
    private var haloMesh: Mesh? = null
    private var plan: CornerShow? = null

    override fun onSurfaceCreated(gl: GL10?, config: EGLConfig?) {
        room = Program(Shaders.VERTEX, Shaders.ROOM)
        halo = Program(Shaders.VERTEX, Shaders.HALO)
        globe = Program(Shaders.VERTEX, Shaders.GLOBE)
        rim = Program(Shaders.VERTEX, Shaders.RIM)
        sphere = Mesh.sphere(96)
        earthMap = Textures.load(assets, "astre-terre.jpg")
        moonMap = Textures.load(assets, "astre-lune.jpg")
        builtFor = null
    }

    override fun onSurfaceChanged(gl: GL10?, w: Int, h: Int) {
        width = w
        height = h
    }

    override fun onDrawFrame(gl: GL10?) {
        val now = System.nanoTime()
        val dt = if (lastFrameAt == 0L) 0f else (now - lastFrameAt) / 1e9f
        if (lastFrameAt != 0L) {
            val ms = (now - lastFrameAt) / 1e6f
            frameInterval = if (frameInterval == 0f) ms else frameInterval * 0.95f + ms * 0.05f
        }
        lastFrameAt = now
        GLES30.glDisable(GLES30.GL_SCISSOR_TEST)
        GLES30.glViewport(0, 0, width, height)
        GLES30.glClearColor(0f, 0f, 0f, 1f)
        GLES30.glClear(GLES30.GL_COLOR_BUFFER_BIT or GLES30.GL_DEPTH_BUFFER_BIT)
        val f = frame ?: return
        if (!f.layout.corner) return
        build(f)
        val p = plan ?: return
        val target = trackedEye ?: p.restEye
        val before = shownEye
        val eye = if (before == null || trackedEye != null) target else ease(before, target, dt)
        shownEye = eye
        val rig = Rig.corner(f.layout.width, f.layout.floorDepth, f.layout.wallHeight, f.layout.lift)
        val (wallPx, floorPx) = FoldSplit.viewports(width, height, f.wallBottom, f.floorTop)
        val t = (SystemClock.elapsedRealtime() - start) / 1000f
        draw(ProjectionMatrixBuilder.eyeView(rig.wall, eye), wallPx, f.layout, p, t)
        draw(ProjectionMatrixBuilder.eyeView(rig.floor, eye), floorPx, f.layout, p, t)
    }

    /** Le décor ne change qu'avec la disposition et le grossissement. */
    private fun build(f: Frame) {
        val key = RoomKey(f.layout, f.zoom)
        if (key == builtFor) return
        builtFor = key
        val l = f.layout
        val p = l.cornerShow(spread = EARTH_SPREAD, zoom = f.zoom, advance = 0f)
        plan = p
        val s = sin(l.lift)
        val c = cos(l.lift)
        fun onWall(u: Float, v: Float) = Vec3(u, v * s, -v * c)
        val more = OVERFLOW * p.pitch
        val side = l.width / 2 + more
        val top = l.wallHeight + more
        wallMesh = Mesh.quad(
            listOf(onWall(-side, 0f), onWall(side, 0f), onWall(side, top), onWall(-side, top)),
            listOf(0f to 0f, 2 * side to 0f, 2 * side to top, 0f to top),
        )
        val deep = l.floorDepth + more
        floorMesh = Mesh.quad(
            listOf(Vec3(side, 0f, 0f), Vec3(-side, 0f, 0f), Vec3(-side, 0f, deep), Vec3(side, 0f, deep)),
            listOf(2 * side to 0f, 0f to 0f, 0f to deep, 2 * side to deep),
        )
        val r = p.haloRadius
        haloMesh = Mesh.quad(
            listOf(Vec3(-r, 0f, r), Vec3(r, 0f, r), Vec3(r, 0f, -r), Vec3(-r, 0f, -r)),
            listOf(0f to 0f, 1f to 0f, 1f to 1f, 0f to 1f),
        )
    }

    private fun draw(view: EyeView, px: PixelRect, l: Layout, p: CornerShow, t: Float) {
        GLES30.glViewport(px.x, px.y, px.width, px.height)
        GLES30.glEnable(GLES30.GL_SCISSOR_TEST)
        GLES30.glScissor(px.x, px.y, px.width, px.height)
        val vp = view.viewProjection
        // Le décor entier recule de `anchor` : le milieu de l'objet tombe sur la charnière.
        val roomToWorld = Mat4.translation(-p.anchor)

        // Le mur et le sol : sans profondeur, ils ne cachent rien.
        GLES30.glDisable(GLES30.GL_DEPTH_TEST)
        GLES30.glDepthMask(false)
        GLES30.glDisable(GLES30.GL_BLEND)
        room.use()
        room.set("uViewProjection", vp)
        room.set("uModel", roomToWorld)
        room.set("uPitch", p.pitch)
        room.set("uFloor", 0f)
        wallMesh?.draw()
        val dark = p.anchor.z * FLOOR_FADE_START
        room.set("uFloor", 1f)
        room.set("uDark", dark)
        room.set("uLit", max(dark + 0.004f, p.anchor.z * FLOOR_FADE_END))
        floorMesh?.draw()

        // L'anneau de lumière : il s'ajoute au sol.
        GLES30.glEnable(GLES30.GL_BLEND)
        GLES30.glBlendFunc(GLES30.GL_ONE, GLES30.GL_ONE)
        halo.use()
        halo.set("uViewProjection", vp)
        halo.set("uModel", roomToWorld * Mat4.translation(Vec3(0f, 0.0002f, p.standDepth)) * Mat4.rotationY(t * 0.3f))
        halo.set("uTint", HALO_TINT)
        halo.set("uGlow", 1f)
        haloMesh?.draw()

        // L'objet : la Terre et la Lune.
        GLES30.glDisable(GLES30.GL_BLEND)
        GLES30.glEnable(GLES30.GL_DEPTH_TEST)
        GLES30.glDepthMask(true)
        GLES30.glClear(GLES30.GL_DEPTH_BUFFER_BIT)
        val stand = roomToWorld * Mat4.translation(Vec3(0f, 0f, p.standDepth)) * Mat4.scale(p.size)
        val float = stand * Mat4.translation(Vec3(0f, AFLOAT + 0.014f * sin(t * 0.8f), 0f))
        val axis = float * Mat4.rotationZ(0.409f)
        val earth = axis * Mat4.rotationY(t * 0.3f) * Mat4.scale(0.30f)
        val a = t * 0.42f + 0.9f
        val moon = float * Mat4.rotationX(0.09f) * Mat4.translation(Vec3(sin(a) * 0.43f, 0f, cos(a) * 0.43f)) *
            Mat4.rotationY(a) * Mat4.scale(0.082f)
        val projector = (roomToWorld * Mat4.translation(Vec3(0f, 0f, p.standDepth))).transform(
            Vec3(p.size * 0.5f, max(p.size * 4.5f, 0.2f), p.size * 0.9f),
        )
        globe.use()
        globe.set("uViewProjection", vp)
        globe.set("uLight", Vec3(projector[0], projector[1], projector[2]))
        globe.set("uAmbient", 0.14f)
        globe.set("uMap", 0)
        GLES30.glActiveTexture(GLES30.GL_TEXTURE0)
        GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, earthMap)
        globe.set("uModel", earth)
        sphere.draw()
        GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, moonMap)
        globe.set("uModel", moon)
        sphere.draw()

        // L'atmosphère : un liseré bleu sur le bord du disque.
        GLES30.glEnable(GLES30.GL_BLEND)
        GLES30.glBlendFunc(GLES30.GL_ONE, GLES30.GL_ONE)
        GLES30.glDepthMask(false)
        rim.use()
        rim.set("uViewProjection", vp)
        rim.set("uModel", axis * Mat4.scale(0.307f))
        rim.set("uEye", view.eye)
        rim.set("uTint", ATMOSPHERE)
        rim.set("uEdge", 3f)
        sphere.draw()
        GLES30.glDepthMask(true)
        GLES30.glDisable(GLES30.GL_BLEND)
    }

    companion object {
        /** Le rayon que la Terre et la Lune balaient en tournant, en hauteurs d'objet (le socle ordinaire, iOS). */
        const val EARTH_SPREAD = 0.52f
        const val AFLOAT = 0.5f
        /** De combien de points le décor déborde de l'écran de chaque côté. */
        const val OVERFLOW = 34f
        const val FLOOR_FADE_START = 0.3f
        const val FLOOR_FADE_END = 1.5f
        val HALO_TINT = Vec3(0x9F / 255f, 0xD0 / 255f, 1f)
        val ATMOSPHERE = Vec3(0x4F / 255f, 0xA8 / 255f, 1f)
    }
}
