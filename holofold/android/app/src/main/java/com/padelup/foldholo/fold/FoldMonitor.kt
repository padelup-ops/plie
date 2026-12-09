package com.padelup.foldholo.fold

import android.app.Activity
import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.repeatOnLifecycle
import androidx.window.layout.FoldingFeature
import androidx.window.layout.WindowInfoTracker
import androidx.window.layout.WindowMetricsCalculator
import kotlinx.coroutines.launch

/**
 * Suit le pli de l'écran : sa place et sa posture par Jetpack WindowManager, l'angle de la charnière par le capteur
 * public d'Android (Sensor.TYPE_HINGE_ANGLE, Android 11). Aucune API privée.
 */
class FoldMonitor(private val activity: Activity, private val onChange: (FoldReading) -> Unit) : SensorEventListener {
    private val sensors = activity.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private val hingeSensor: Sensor? = sensors.getDefaultSensor(Sensor.TYPE_HINGE_ANGLE)
    private var fold: FoldReading.Fold? = null
    private var hinge: Float? = null

    val hasHingeSensor: Boolean get() = hingeSensor != null

    fun start(owner: LifecycleOwner) {
        owner.lifecycleScope.launch {
            owner.repeatOnLifecycle(Lifecycle.State.STARTED) {
                WindowInfoTracker.getOrCreate(activity).windowLayoutInfo(activity).collect { info ->
                    val feature = info.displayFeatures.filterIsInstance<FoldingFeature>().firstOrNull()
                    fold = feature?.let {
                        FoldReading.Fold(
                            halfOpened = it.state == FoldingFeature.State.HALF_OPENED,
                            horizontal = it.orientation == FoldingFeature.Orientation.HORIZONTAL,
                            top = it.bounds.top,
                            bottom = it.bounds.bottom,
                        )
                    }
                    publish()
                }
            }
        }
    }

    fun resume() {
        hingeSensor?.let { sensors.registerListener(this, it, SensorManager.SENSOR_DELAY_UI) }
        publish()
    }

    fun pause() {
        sensors.unregisterListener(this)
    }

    override fun onSensorChanged(event: SensorEvent) {
        if (event.sensor.type == Sensor.TYPE_HINGE_ANGLE && event.values.isNotEmpty()) {
            hinge = event.values[0]
            publish()
        }
    }

    override fun onAccuracyChanged(sensor: Sensor, accuracy: Int) = Unit

    private fun publish() {
        val bounds = WindowMetricsCalculator.getOrCreate().computeCurrentWindowMetrics(activity).bounds
        val metrics = activity.resources.displayMetrics
        onChange(
            FoldReading(
                windowWidth = bounds.width(), windowHeight = bounds.height(), fold = fold,
                hingeDegrees = hinge, xdpi = metrics.xdpi, ydpi = metrics.ydpi,
            ),
        )
    }
}
