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
import android.view.GestureDetector
import android.view.Gravity
import android.view.MotionEvent
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.LinearLayout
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
import com.padelup.foldholo.render.Gallery
import com.padelup.foldholo.tracking.CameraPose
import com.padelup.foldholo.tracking.EyeMath
import com.padelup.foldholo.tracking.FaceTracker
import com.padelup.foldholo.tracking.PointFilter
import java.util.Locale
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.roundToInt

class MainActivity : ComponentActivity() {
    companion object {
        const val TAG = "FoldHolo"
        private const val METRES_PER_INCH = 0.0254f
        /** Au-delà, le visage est perdu et l'œil revient à sa place de repos. */
        private const val LOST_AFTER_NS = 600_000_000L
        private const val GREETING_DELAY = 1_000L
        private const val GREETING_SHOWN = 8_000L
    }

    private lateinit var surface: GLSurfaceView
    private lateinit var renderer: CornerRenderer
    private lateinit var status: TextView
    /** La consigne de position, au centre de l'écran, tant que le coin n'est pas possible. */
    private lateinit var guide: TextView
    private lateinit var name: TextView
    private lateinit var hint: TextView
    private lateinit var sounds: SoundBoard
    private var shown = 0
    private lateinit var greeting: LinearLayout
    /** La surprise des fêtes : pendant la saison, le premier toucher projette le sapin, avec des vœux. */
    private var surprise = false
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
        guide = TextView(this).apply {
            setTextColor(Color.argb(235, 236, 232, 223))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 20f)
            gravity = Gravity.CENTER
            val pad = (36 * resources.displayMetrics.density).roundToInt()
            setPadding(pad, pad, pad, pad)
            visibility = android.view.View.GONE
        }
        val root = FrameLayout(this)
        root.setBackgroundColor(Color.BLACK)
        root.addView(surface, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        root.addView(
            status,
            FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.TOP),
        )
        root.addView(guide, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER))
        greeting = greetingView()
        root.addView(greeting, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.TOP))
        root.addView(galleryBar(), FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM))
        setContentView(root)
        sounds = SoundBoard(assets)
        renderer.onSound = { name, volume -> runOnUiThread { sounds.play(name, volume) } }
        listenToTouches()

        // Pour les captures de la CI : l'objet à montrer, et s'il est déjà appelé.
        val today = java.util.Calendar.getInstance()
        surprise = if (intent.hasExtra("festive")) intent.getBooleanExtra("festive", false)
        else Gallery.inSeason(today.get(java.util.Calendar.MONTH) + 1, today.get(java.util.Calendar.DAY_OF_MONTH))
        intent.getStringExtra("exhibit")?.let { id -> Gallery.ids.indexOf(id).takeIf { it >= 0 }?.let { show(it) } }
        if (intent.getBooleanExtra("summon", false)) summon(true)
        // Pour les images de la fiche Google Play : sans le texte de diagnostic en haut de l'écran.
        if (intent.getBooleanExtra("clean", false)) status.visibility = android.view.View.GONE
        updateHint()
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
        sounds.release()
        super.onDestroy()
    }

    private fun label(text: String, size: Float, alpha: Int = 230) = TextView(this).apply {
        this.text = text
        setTextColor(Color.argb(alpha, 255, 255, 255))
        setTextSize(TypedValue.COMPLEX_UNIT_SP, size)
        gravity = Gravity.CENTER
        val pad = (12 * resources.displayMetrics.density).roundToInt()
        setPadding(pad, pad / 2, pad, pad / 2)
    }

    /** Le choix de l'objet, en bas de l'écran : le précédent, son nom, le suivant. */
    private fun galleryBar(): LinearLayout {
        hint = label("", 12f, 170)
        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
        }
        val previous = label("‹", 26f).apply { setOnClickListener { show(shown - 1) } }
        name = label("", 15f)
        val next = label("›", 26f).apply { setOnClickListener { show(shown + 1) } }
        row.addView(previous)
        row.addView(name, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
        row.addView(next)
        val bar = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            val pad = (10 * resources.displayMetrics.density).roundToInt()
            setPadding(pad, 0, pad, pad)
        }
        bar.addView(hint)
        bar.addView(row)
        show(0)
        return bar
    }

    private fun show(index: Int) {
        val count = Gallery.ids.size
        shown = ((index % count) + count) % count
        val id = Gallery.ids[shown]
        if (id != renderer.exhibitId) {
            renderer.exhibitId = id
            if (renderer.isSummoned) {
                renderer.replay()
                sounds.play("holo-rise", 0.7f, exclusive = true)
            }
        }
        name.text = getString(
            when (id) {
                "moon" -> R.string.exhibit_moon
                "planet" -> R.string.exhibit_saturn
                "jupiter" -> R.string.exhibit_jupiter
                "mars" -> R.string.exhibit_mars
                Gallery.FESTIVE -> R.string.exhibit_festive
                "trex" -> R.string.exhibit_trex
                "diplodocus" -> R.string.exhibit_diplodocus
                else -> R.string.exhibit_earth
            },
        )
    }

    /** Appelle l'objet ou le renvoie. Pendant les fêtes, le premier appel projette le sapin, avec les vœux. */
    private fun summon(on: Boolean) {
        val wish = on && surprise
        if (wish) {
            surprise = false
            show(Gallery.ids.indexOf(Gallery.FESTIVE))
        }
        if (!renderer.summon(on)) return
        if (wish) {
            sounds.play("holo-fete", 0.9f, exclusive = true)
            // Le minutage ne dépend pas des animations : quand elles sont coupées (réglage
            // d'accessibilité), un fondu dure zéro seconde et ses délais aussi.
            hideGreeting()
            greeting.alpha = 0f
            greeting.postDelayed(showGreeting, GREETING_DELAY)
            greeting.postDelayed(fadeGreeting, GREETING_DELAY + GREETING_SHOWN)
        } else {
            sounds.play(if (on) "holo-rise" else "holo-fall", if (on) 1f else 0.8f, exclusive = true)
            if (!on) hideGreeting()
        }
        updateHint()
    }

    private val showGreeting = Runnable {
        greeting.visibility = android.view.View.VISIBLE
        greeting.animate().alpha(1f).setDuration(900)
    }

    private val fadeGreeting = Runnable {
        greeting.animate().alpha(0f).setDuration(600).withEndAction { greeting.visibility = android.view.View.GONE }
    }

    private fun hideGreeting() {
        greeting.removeCallbacks(showGreeting)
        greeting.removeCallbacks(fadeGreeting)
        greeting.animate().cancel()
        greeting.visibility = android.view.View.GONE
    }

    /** Les vœux, en haut de l'écran : « Joyeuses fêtes de fin d'année ! ». */
    private fun greetingView() = LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL
        gravity = Gravity.CENTER_HORIZONTAL
        visibility = android.view.View.GONE
        val pad = (28 * resources.displayMetrics.density).roundToInt()
        setPadding(pad, pad * 2, pad, 0)
        addView(label("✦", 22f).apply { setTextColor(Color.rgb(0xFF, 0xD8, 0x6B)) })
        addView(label(getString(R.string.festive_title), 28f).apply {
            setTextColor(Color.rgb(0xFF, 0xE0, 0x8A))
            typeface = android.graphics.Typeface.SERIF
            setShadowLayer(24f, 0f, 0f, Color.argb(115, 0xFF, 0xC9, 0x4A))
        })
        addView(label(getString(R.string.festive_line), 13f, 210))
    }

    private fun updateHint() {
        hint.text = getString(if (renderer.isSummoned) R.string.hint_dismiss else R.string.hint_summon)
    }

    /** Toucher : l'objet apparaît, ou repart. Glisser sur l'écran : il tourne, d'un demi-tour pour toute la largeur. */
    private fun listenToTouches() {
        val detector = GestureDetector(
            this,
            object : GestureDetector.SimpleOnGestureListener() {
                override fun onDown(e: MotionEvent) = true

                override fun onSingleTapUp(e: MotionEvent): Boolean {
                    summon(!renderer.isSummoned)
                    return true
                }

                override fun onScroll(e1: MotionEvent?, e2: MotionEvent, dx: Float, dy: Float): Boolean {
                    if (abs(dx) > abs(dy) && surface.width > 0) renderer.turn(-dx / surface.width * PI.toFloat())
                    return true
                }
            },
        )
        surface.setOnTouchListener { _, event -> detector.onTouchEvent(event) }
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
            // Le coin n'est pas possible : on dit quoi faire, en grand. Un pliable « livre » (Galaxy Z Fold, Pixel
            // Fold…) tenu en mode livre a un pli vertical : il faut le tourner à l'horizontale.
            val advice = when {
                layout != null -> null
                r?.fold == null -> getString(R.string.open_phone)
                !r.fold.horizontal -> getString(R.string.turn_landscape)
                else -> getString(R.string.fold_halfway)
            }
            guide.text = advice ?: ""
            guide.visibility = if (advice == null) android.view.View.GONE else android.view.View.VISIBLE
            status.text = if (r == null || layout == null) {
                ""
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
                val mount = (if (mountSupposed) " · " + getString(R.string.mount_supposed) else "") +
                    (if (r.postureFromHinge) " · " + getString(R.string.posture_from_hinge) else "")
                val fps = renderer.frameInterval.takeIf { it > 0f }?.let { " · " + getString(R.string.frame_rate, (1000f / it).roundToInt()) } ?: ""
                "$angle · $size\n$face$mount$fps"
            }
            ticker.postDelayed(this, 500)
        }
    }
}
