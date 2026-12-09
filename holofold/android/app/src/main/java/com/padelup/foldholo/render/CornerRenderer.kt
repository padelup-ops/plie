package com.padelup.foldholo.render

import android.content.res.AssetManager
import android.opengl.GLES30
import android.opengl.GLSurfaceView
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

    /** Joue un son de l'app ; appelé depuis le fil du rendu, à l'interface de le renvoyer sur le sien. */
    @Volatile var onSound: ((String, Float) -> Unit)? = null

    /** L'objet demandé par l'interface. */
    @Volatile var exhibitId: String = Gallery.ids.first()

    /** L'écart moyen entre deux images dessinées, en millisecondes, mesuré ici (moyenne glissante). 0 : pas encore mesuré. */
    @Volatile var frameInterval: Float = 0f
        private set
    private var lastFrameAt = 0L
    private var startedAt = 0L

    // L'apparition et la rotation, changées depuis l'interface : protégées par `lock`.
    private val lock = Any()
    private var summoned = false
    private var riseFrom = 0f
    private var riseSince = 0f
    private var spin = 0f
    private var nudge = 0f

    private lateinit var room: Program
    private lateinit var halo: Program
    private lateinit var beams: Program
    private lateinit var kit: Kit
    private lateinit var painter: Painter
    private var exhibit: Exhibit? = null
    private var shownAt = 0f
    private var width = 1
    private var height = 1
    @Volatile private var clock = 0f

    private data class RoomKey(val layout: Layout, val zoom: Float, val spread: Float, val middle: Float, val stance: Float)
    private var builtFor: RoomKey? = null
    private var wallMesh: Mesh? = null
    private var floorMesh: Mesh? = null
    private var haloMesh: Mesh? = null
    private var beamMesh: Mesh? = null
    private var plan: CornerShow? = null

    /** Appelle l'objet (des faisceaux montent, il est révélé de bas en haut) ou le renvoie. Rend vrai si l'état change. */
    fun summon(on: Boolean): Boolean = synchronized(lock) {
        if (on == summoned) return false
        riseFrom = currentRise()
        riseSince = clock
        summoned = on
        true
    }

    /** Un autre objet choisi pendant que la scène est appelée se dessine lui aussi de bas en haut. */
    fun replay() = synchronized(lock) {
        if (summoned) {
            riseFrom = 0f
            riseSince = clock
        }
    }

    val isSummoned: Boolean get() = synchronized(lock) { summoned }

    /** Fait tourner l'objet de `radians`, du doigt. */
    fun turn(radians: Float) = synchronized(lock) { nudge += radians }

    private fun currentRise() = Summon.rise(riseFrom, clock - riseSince, summoned)

    override fun onSurfaceCreated(gl: GL10?, config: EGLConfig?) {
        room = Program(Shaders.VERTEX, Shaders.ROOM)
        halo = Program(Shaders.VERTEX, Shaders.HALO)
        beams = Program(Shaders.VERTEX, Shaders.BEAMS)
        kit = Kit(assets)
        painter = Painter(kit)
        exhibit = null
        builtFor = null
    }

    override fun onSurfaceChanged(gl: GL10?, w: Int, h: Int) {
        width = w
        height = h
    }

    override fun onDrawFrame(gl: GL10?) {
        val now = System.nanoTime()
        if (startedAt == 0L) startedAt = now
        // Les mouvements suivent le temps réel, même si les images se font attendre ; seul le lissage borne son pas.
        val dt = if (lastFrameAt == 0L) 0f else ((now - lastFrameAt) / 1e9f).coerceAtMost(0.1f)
        if (lastFrameAt != 0L) {
            val ms = (now - lastFrameAt) / 1e6f
            frameInterval = if (frameInterval == 0f) ms else frameInterval * 0.95f + ms * 0.05f
        }
        lastFrameAt = now
        clock = (now - startedAt) / 1e9f

        GLES30.glDisable(GLES30.GL_SCISSOR_TEST)
        GLES30.glViewport(0, 0, width, height)
        GLES30.glClearColor(0f, 0f, 0f, 1f)
        GLES30.glClear(GLES30.GL_COLOR_BUFFER_BIT or GLES30.GL_DEPTH_BUFFER_BIT)
        val f = frame ?: return
        if (!f.layout.corner) return

        val wanted = exhibitId
        if (exhibit?.id != wanted) {
            exhibit = Gallery.build(wanted, kit)
            shownAt = clock
        }
        val e = exhibit ?: return
        build(f, e)
        val p = plan ?: return

        val rise: Float
        synchronized(lock) {
            rise = currentRise()
            // L'objet tourne doucement sur lui-même, et du doigt.
            spin += 0.14f * dt + nudge
            nudge = 0f
        }

        val target = trackedEye ?: p.restEye
        val before = shownEye
        val eye = if (before == null || trackedEye != null) target else ease(before, target, dt)
        shownEye = eye

        val rig = Rig.corner(f.layout.width, f.layout.floorDepth, f.layout.wallHeight, f.layout.lift)
        val (wallPx, floorPx) = FoldSplit.viewports(width, height, f.wallBottom, f.floorTop)
        val state = State(rise, clock - shownAt)
        // Le mouvement avance une fois par image, et seulement quand l'objet est là : renvoyé, il se tait.
        if (Summon.reveal(rise) > 0f && isSummoned) e.animate(state.age) { name, volume -> onSound?.invoke(name, volume) }
        draw(ProjectionMatrixBuilder.eyeView(rig.wall, eye), wallPx, p, e, state)
        draw(ProjectionMatrixBuilder.eyeView(rig.floor, eye), floorPx, p, e, state)
    }

    private data class State(val rise: Float, val age: Float)

    /** Le décor ne change qu'avec la disposition, le grossissement et l'objet. */
    private fun build(f: Frame, e: Exhibit) {
        val key = RoomKey(f.layout, f.zoom, e.spread, e.middle, e.stance)
        if (key == builtFor) return
        builtFor = key
        val l = f.layout
        val p = l.cornerShow(spread = e.spread, zoom = f.zoom, advance = 0f, middle = e.middle, stance = e.stance)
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
        beamMesh = Mesh.funnel(r * 0.74f, r * 0.96f, p.size * 1.3f)
    }

    private fun draw(view: EyeView, px: PixelRect, p: CornerShow, e: Exhibit, s: State) {
        GLES30.glViewport(px.x, px.y, px.width, px.height)
        GLES30.glEnable(GLES30.GL_SCISSOR_TEST)
        GLES30.glScissor(px.x, px.y, px.width, px.height)
        val vp = view.viewProjection
        // Le décor entier recule de `anchor` : le milieu de l'objet tombe sur la charnière.
        val roomToWorld = Mat4.translation(-p.anchor)
        val standAt = roomToWorld * Mat4.translation(Vec3(0f, 0f, p.standDepth))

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

        // L'anneau de lumière : il respire tant qu'il attend, il brille quand l'objet est là. Il s'ajoute au sol.
        val rays = Summon.beams(s.rise)
        val revealed = Summon.reveal(s.rise)
        val waiting = 0.62f + 0.2f * sin(clock * 2.4f)
        GLES30.glEnable(GLES30.GL_BLEND)
        GLES30.glBlendFunc(GLES30.GL_ONE, GLES30.GL_ONE)
        halo.use()
        halo.set("uViewProjection", vp)
        halo.set("uModel", standAt * Mat4.translation(Vec3(0f, 0.0002f, 0f)) * Mat4.rotationY(spin))
        halo.set("uTint", HALO_TINT)
        halo.set("uGlow", waiting + (1.15f - waiting) * rays)
        haloMesh?.draw()

        // Les faisceaux : ils montent d'abord, à plein éclat, puis s'adoucissent une fois l'objet révélé.
        val shine = rays * (1f - 0.62f * revealed) * (1f + 0.06f * sin(clock * 11f))
        if (rays > 0.001f && shine > 0.001f) {
            GLES30.glEnable(GLES30.GL_CULL_FACE)
            beams.use()
            beams.set("uViewProjection", vp)
            beams.set("uModel", standAt * Mat4.translation(Vec3(0f, 0.0003f, 0f)) * Mat4.rotationY(clock * 0.12f) * Mat4.scale(1f, rays, 1f))
            beams.set("uTint", HALO_TINT)
            beams.set("uShine", shine)
            beams.set("uRays", 0)
            GLES30.glActiveTexture(GLES30.GL_TEXTURE0)
            GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, kit.rays)
            beamMesh?.draw()
            GLES30.glDisable(GLES30.GL_CULL_FACE)
        }
        GLES30.glDisable(GLES30.GL_BLEND)

        // L'objet, révélé de bas en haut. Tant que rien n'est révélé, il n'est pas dessiné du tout.
        if (revealed <= 0f) return
        GLES30.glEnable(GLES30.GL_DEPTH_TEST)
        GLES30.glDepthMask(true)
        GLES30.glClear(GLES30.GL_DEPTH_BUFFER_BIT)
        val floorY = -p.anchor.y
        painter.viewProjection = vp
        painter.stand = standAt * Mat4.scale(p.size) * Mat4.rotationY(spin)
        painter.light = standAt.transform(Vec3(p.size * 0.5f, max(p.size * 4.5f, 0.2f), p.size * 0.9f)).let { Vec3(it[0], it[1], it[2]) }
        painter.eye = view.eye
        painter.cut = if (revealed >= 1f) 10_000f else floorY + p.size * e.tall * revealed
        painter.band = p.size * 0.045f
        painter.presence = Summon.presence(s.age)
        e.draw(painter, s.age)
        GLES30.glDisable(GLES30.GL_DEPTH_TEST)
        report(e)
    }

    private var reportedAt = -10f

    /** Pour le journal : une fois toutes les deux secondes, l'objet dessiné, sa taille, et la dernière erreur OpenGL. */
    private fun report(e: Exhibit) {
        if (clock - reportedAt < 2f) return
        reportedAt = clock
        val error = GLES30.glGetError()
        android.util.Log.i("FoldHolo", "Rendu : ${e.id}, taille ${plan?.size} m, erreur GL 0x${Integer.toHexString(error)}")
    }

    companion object {
        /** De combien de points le décor déborde de l'écran de chaque côté. */
        const val OVERFLOW = 34f
        const val FLOOR_FADE_START = 0.3f
        const val FLOOR_FADE_END = 1.5f
        val HALO_TINT = Vec3(0x9F / 255f, 0xD0 / 255f, 1f)
    }
}
