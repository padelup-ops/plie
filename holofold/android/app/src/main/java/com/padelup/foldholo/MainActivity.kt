package com.padelup.foldholo

import android.graphics.Color
import android.opengl.GLSurfaceView
import android.os.Bundle
import android.util.Log
import android.util.TypedValue
import android.view.Gravity
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.TextView
import androidx.activity.ComponentActivity
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import com.padelup.foldholo.fold.FoldMonitor
import com.padelup.foldholo.fold.FoldReading
import com.padelup.foldholo.render.CornerRenderer
import java.util.Locale
import kotlin.math.roundToInt

class MainActivity : ComponentActivity() {
    companion object {
        const val TAG = "FoldHolo"
    }

    private lateinit var surface: GLSurfaceView
    private lateinit var renderer: CornerRenderer
    private lateinit var status: TextView
    private lateinit var monitor: FoldMonitor
    private var reading: FoldReading? = null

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
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
            gravity = Gravity.CENTER
            val pad = (16 * resources.displayMetrics.density).roundToInt()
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
    }

    override fun onResume() {
        super.onResume()
        surface.onResume()
        monitor.resume()
    }

    override fun onPause() {
        monitor.pause()
        surface.onPause()
        super.onPause()
    }

    /** Une nouvelle mesure du pli : la disposition en mètres, et le pli ramené dans la zone de dessin. */
    private fun apply(r: FoldReading) {
        if (r != reading) Log.i(TAG, "Pli : $r")
        reading = r
        val layout = r.layout()
        val fold = r.fold
        if (layout == null || fold == null || surface.height == 0) {
            renderer.frame = null
            status.text = getString(R.string.fold_halfway)
            return
        }
        val at = IntArray(2)
        surface.getLocationInWindow(at)
        renderer.frame = CornerRenderer.Frame(
            layout = layout, wallBottom = fold.top - at[1], floorTop = fold.bottom - at[1], eye = null,
        )
        val angle = r.hingeDegrees?.let { getString(R.string.hinge_measured, it.roundToInt()) }
            ?: getString(R.string.hinge_supposed)
        val size = getString(
            R.string.size_announced,
            String.format(Locale.getDefault(), "%.1f", layout.width * 100),
            String.format(Locale.getDefault(), "%.1f", layout.wallHeight * 100),
            String.format(Locale.getDefault(), "%.1f", layout.floorDepth * 100),
        )
        status.text = getString(R.string.status_line, angle, size, getString(R.string.eye_rest))
    }
}
