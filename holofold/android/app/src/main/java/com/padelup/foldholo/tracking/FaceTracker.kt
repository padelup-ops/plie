package com.padelup.foldholo.tracking

import android.content.Context
import android.hardware.camera2.CameraCharacteristics
import android.util.Log
import androidx.annotation.OptIn
import androidx.camera.camera2.interop.Camera2CameraInfo
import androidx.camera.camera2.interop.ExperimentalCamera2Interop
import androidx.camera.core.CameraSelector
import androidx.camera.core.ExperimentalGetImage
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.resolutionselector.AspectRatioStrategy
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleOwner
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.face.FaceDetection
import com.google.mlkit.vision.face.FaceDetectorOptions
import com.google.mlkit.vision.face.FaceLandmark
import com.padelup.foldholo.geometry.Vec3
import java.util.concurrent.Executors

/**
 * Suit les yeux avec la caméra avant (CameraX) et la détection de visage de ML Kit, livrée dans l'APK.
 *
 * La direction des yeux vient de leur place dans l'image et de l'optique annoncée par Camera2. Leur distance est
 * ESTIMÉE : elle suppose un écart de 63 mm entre les deux yeux, qui n'est pas mesuré.
 */
class FaceTracker(private val context: Context, private val onSeen: (Sighting?) -> Unit) {
    /** Ce que la caméra a vu sur une image. */
    data class Sighting(
        /** Le milieu des yeux, repère de la caméra tournée comme l'écran (mètres). La distance est estimée. */
        val eye: Vec3,
        /** L'instant de l'image, en nanosecondes (horloge du capteur). */
        val stamp: Long,
    )

    /** L'optique lue sur la caméra choisie ; `null` tant qu'elle n'est pas lue, ou si Camera2 ne la donne pas. */
    @Volatile var optics: Optics? = null
        private set

    /** Les images analysées par seconde, mesurées (moyenne glissante). */
    @Volatile var rate: Float = 0f
        private set

    private val executor = Executors.newSingleThreadExecutor()
    private val detector = FaceDetection.getClient(
        FaceDetectorOptions.Builder()
            .setPerformanceMode(FaceDetectorOptions.PERFORMANCE_MODE_FAST)
            .setLandmarkMode(FaceDetectorOptions.LANDMARK_MODE_ALL)
            .setMinFaceSize(0.12f)
            .build(),
    )
    private var lastStamp = 0L

    @OptIn(ExperimentalCamera2Interop::class)
    fun start(owner: LifecycleOwner) {
        val future = ProcessCameraProvider.getInstance(context)
        future.addListener({
            val provider = future.get()
            if (!provider.hasCamera(CameraSelector.DEFAULT_FRONT_CAMERA)) {
                Log.w(TAG, "Pas de caméra avant")
                return@addListener
            }
            val analysis = ImageAnalysis.Builder()
                .setResolutionSelector(
                    ResolutionSelector.Builder()
                        .setAspectRatioStrategy(AspectRatioStrategy.RATIO_4_3_FALLBACK_AUTO_STRATEGY)
                        .build(),
                )
                .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
                .build()
            analysis.setAnalyzer(executor) { analyze(it) }
            provider.unbindAll()
            val camera = provider.bindToLifecycle(owner, CameraSelector.DEFAULT_FRONT_CAMERA, analysis)
            val info = Camera2CameraInfo.from(camera.cameraInfo)
            val focal = info.getCameraCharacteristic(CameraCharacteristics.LENS_INFO_AVAILABLE_FOCAL_LENGTHS)?.firstOrNull()
            val sensor = info.getCameraCharacteristic(CameraCharacteristics.SENSOR_INFO_PHYSICAL_SIZE)
            optics = if (focal != null && sensor != null) Optics(focal, sensor.width, sensor.height) else null
            Log.i(TAG, "Caméra avant ${info.cameraId} : optique annoncée $optics")
        }, ContextCompat.getMainExecutor(context))
    }

    @OptIn(ExperimentalGetImage::class)
    private fun analyze(proxy: ImageProxy) {
        val image = proxy.image
        val lens = optics
        if (image == null || lens == null || !lens.isUsable) {
            proxy.close()
            return
        }
        val rotation = proxy.imageInfo.rotationDegrees
        val stamp = proxy.imageInfo.timestamp
        val focal = lens.focalPixels(maxOf(proxy.width, proxy.height), minOf(proxy.width, proxy.height))
        val upright = rotation % 180 != 0
        val width = if (upright) proxy.height else proxy.width
        val height = if (upright) proxy.width else proxy.height
        detector.process(InputImage.fromMediaImage(image, rotation))
            .addOnSuccessListener { faces ->
                val face = faces.maxByOrNull { it.boundingBox.width() }
                val left = face?.getLandmark(FaceLandmark.LEFT_EYE)?.position
                val right = face?.getLandmark(FaceLandmark.RIGHT_EYE)?.position
                val eye = if (left != null && right != null) {
                    EyeMath.eyeInCamera(left.x to left.y, right.x to right.y, width, height, focal)
                } else {
                    null
                }
                onSeen(eye?.let { Sighting(it, stamp) })
            }
            .addOnFailureListener { Log.w(TAG, "Détection refusée", it) }
            .addOnCompleteListener {
                if (lastStamp != 0L && stamp > lastStamp) {
                    val hz = 1e9f / (stamp - lastStamp)
                    rate = if (rate == 0f) hz else rate * 0.9f + hz * 0.1f
                }
                lastStamp = stamp
                proxy.close()
            }
    }

    fun stop() {
        detector.close()
        executor.shutdown()
    }

    companion object {
        const val TAG = "FoldHolo"
    }
}
