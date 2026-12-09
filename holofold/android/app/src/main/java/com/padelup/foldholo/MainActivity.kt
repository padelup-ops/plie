package com.padelup.foldholo

import android.Manifest
import android.content.pm.PackageManager
import android.graphics.Color
import android.opengl.GLSurfaceView
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.util.TypedValue
import android.view.Gravity
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.TextView
import androidx.activity.ComponentActivity
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.ContextCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import com.padelup.foldholo.fold.FoldMonitor
import com.padelup.foldholo.fold.FoldReading
import com.padelup.foldholo.geometry.Layout
import com.padelup.foldholo.render.CornerRenderer
import com.padelup.foldholo.tracking.CameraPose
import com.padelup.foldholo.tracking.EyeMath
import com.padelup.foldholo.tracking.FaceTracker
import com.padelup.foldholo.tracking.PointFilter
import java.util.Locale
import kotlin.math.roundToInt

class MainActivity : ComponentActivity() {
    companion object {
        const val TAG = "FoldHolo"
        private const val METRES_PER_INCH = 0.0254f
        /** Au-delà, le visage est perdu et l'œil revient à sa place de repos. */
        private const val LOST_AFTER_NS = 600_000_000L
    }

    private lateinit var surface: GLSurfaceView
    private lateinit var renderer: CornerRenderer
    private lateinit var status: TextView
    private lateinit var monitor: FoldMonitor
    private var tracker: FaceTracker? = null
    private var reading: FoldReading? = null

    /** La caméra dans le monde, et si sa place est lue sur l'écran (l'encoche) ou supposée. */
    @Volatile private var pose: CameraPose? = null
    @Volatile private var mountSupposed = true
    private val filter = PointFilter()
    @Volatile private var lastSeen = 0L
    @Volatile private var lastDistance = 0f
    private var cameraRefused = false
    private val ticker = Handler(Looper.getMainLooper())

    private val askCamera = registerForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        cameraRefused = !granted
        if (granted) startTracking()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, false)
        window.attributes.layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        WindowInsetsControllerCompat(window, window.decorView).apply {
            hide(WindowInsetsCompat.Type.systemBars())
            systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        }

        renderer = CornerRenderer(assets)
        surface = GLSurfaceView(this).apply {
            setEGLContextClientVersion(3)
            setEGLConfigChooser(8, 8, 8, 8, 16, 0)
            setRenderer(renderer)
            renderMode = GLSurfaceView.RENDERMODE_CONTINUOUSLY
        }
        status = TextView(this).apply {
            setTextColor(Color.argb(220, 255, 255, 255))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            gravity = Gravity.CENTER
            val pad = (14 * resources.displayMetrics.density).roundToInt()
            setPadding(pad, pad, pad, pad)
        }
        val root = FrameLayout(this)
        root.setBackgroundColor(Color.BLACK)
        root.addView(surface, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        root.addView(
            status,
            FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.TOP),
        )
        setContentView(root)
        surface.addOnLayoutChangeListener { _, _, _, _, _, _, _, _, _ -> reading?.let { apply(it) } }

        monitor = FoldMonitor(this) { apply(it) }
        monitor.start(this)

        if (ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
            startTracking()
        } else {
            askCamera.launch(Manifest.permission.CAMERA)
        }
    }

    override fun onResume() {
        super.onResume()
        surface.onResume()
        monitor.resume()
        ticker.post(refresh)
    }

    override fun onPause() {
        ticker.removeCallbacks(refresh)
        monitor.pause()
        surface.onPause()
        super.onPause()
    }

    override fun onDestroy() {
        tracker?.stop()
        super.onDestroy()
    }

    private fun startTracking() {
        if (tracker != null) return
        tracker = FaceTracker(this) { seen -> onSighting(seen) }.also { it.start(this) }
    }

    /** Une image analysée : le milieu des yeux passe du repère de la caméra à celui du monde, puis il est lissé. */
    private fun onSighting(seen: FaceTracker.Sighting?) {
        val p = pose
        if (seen == null || p == null) {
            if (System.nanoTime() - lastSeen > LOST_AFTER_NS) {
                renderer.trackedEye = null
                filter.reset()
            }
            return
        }
        val now = System.nanoTime()
        val dt = if (lastSeen == 0L) 0f else ((now - lastSeen) / 1e9f).coerceAtMost(0.2f)
        lastSeen = now
        lastDistance = seen.eye.z
        val world = p.point(seen.eye)
        // Un œil sous la table ou collé à l'écran n'a pas de sens : la mesure est écartée.
        if (!world.isFinite || world.y < 0.03f) return
        renderer.trackedEye = filter.step(world, dt)
    }

    /** Une nouvelle mesure du pli : la disposition en mètres, et le pli ramené dans la zone de dessin. */
    private fun apply(r: FoldReading) {
        if (r != reading) Log.i(TAG, "Pli : $r")
        reading = r
        val layout = r.layout()
        val fold = r.fold
        if (layout == null || fold == null || surface.height == 0) {
            renderer.frame = null
            pose = null
            refresh.run()
            return
        }
        val at = IntArray(2)
        surface.getLocationInWindow(at)
        val wallBottom = fold.top - at[1]
        val floorTop = fold.bottom - at[1]
        renderer.frame = CornerRenderer.Frame(layout = layout, wallBottom = wallBottom, floorTop = floorTop)
        pose = cameraPose(r, layout, wallBottom, floorTop, at)
        refresh.run()
    }

    /**
     * Où est la caméra avant : au centre de l'encoche que le système déclare (DisplayCutout). Sans encoche déclarée,
     * elle est supposée en haut de l'écran, au milieu, et l'app le dit.
     */
    private fun cameraPose(r: FoldReading, layout: Layout, wallBottom: Int, floorTop: Int, at: IntArray): CameraPose {
        val cut = window.decorView.rootWindowInsets?.displayCutout?.boundingRects?.minByOrNull { it.top }
        val width = surface.width.toFloat()
        val px = cut?.exactCenterX() ?: (width / 2f)
        val py = cut?.exactCenterY()?.minus(at[1]) ?: (r.ydpi * 0.006f / METRES_PER_INCH)
        mountSupposed = cut == null
        val across = (px - at[0] - width / 2f) / r.xdpi * METRES_PER_INCH
        return if (py < wallBottom) {
            CameraPose.onWall(layout.lift, across, (wallBottom - py) / r.ydpi * METRES_PER_INCH)
        } else {
            CameraPose.onFloor(across, (py - floorTop) / r.ydpi * METRES_PER_INCH)
        }
    }

    /** Le texte d'état : ce qui est mesuré, ce qui est annoncé par le système, ce qui est supposé. */
    private val refresh = object : Runnable {
        override fun run() {
            ticker.removeCallbacks(this)
            val r = reading
            val layout = r?.layout()
            status.text = if (r == null || layout == null) {
                getString(R.string.fold_halfway)
            } else {
                val angle = r.hingeDegrees?.let { getString(R.string.hinge_measured, it.roundToInt()) }
                    ?: getString(R.string.hinge_supposed)
                val size = getString(
                    R.string.size_announced,
                    String.format(Locale.getDefault(), "%.1f", layout.width * 100),
                    String.format(Locale.getDefault(), "%.1f", layout.wallHeight * 100),
                    String.format(Locale.getDefault(), "%.1f", layout.floorDepth * 100),
                )
                val t = tracker
                val face = when {
                    cameraRefused -> getString(R.string.camera_refused)
                    t == null -> getString(R.string.eye_rest)
                    t.optics == null -> getString(R.string.optics_missing)
                    renderer.trackedEye == null -> getString(R.string.no_face)
                    else -> getString(
                        R.string.face_tracked,
                        (lastDistance * 100).roundToInt(),
                        (EyeMath.SUPPOSED_INTEROCULAR * 1000).roundToInt(),
                        t.rate.roundToInt(),
                    )
                }
                val mount = if (mountSupposed) " · " + getString(R.string.mount_supposed) else ""
                val fps = renderer.frameInterval.takeIf { it > 0f }?.let { " · " + getString(R.string.frame_rate, (1000f / it).roundToInt()) } ?: ""
                "$angle · $size\n$face$mount$fps"
            }
            ticker.postDelayed(this, 500)
        }
    }
}
