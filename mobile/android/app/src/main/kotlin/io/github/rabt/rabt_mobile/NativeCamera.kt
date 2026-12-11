package io.github.rabt.rabt_mobile

import android.graphics.ImageFormat
import android.graphics.Rect
import android.graphics.YuvImage
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.util.Range
import android.util.Size
import android.view.Surface
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.BasicMessageChannel
import io.flutter.plugin.common.BinaryCodec
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicLong

/**
 * The phone camera, kept entirely native on Android.
 *
 * Raw frames never reach Dart: CameraX shows the preview on a GPU texture
 * and hands frames to a background analyzer that keeps only the latest one
 * (stale frames are dropped before anything is copied). Each frame is
 * rotated / cropped into NV21 and compressed to JPEG by the platform
 * encoder on two worker threads; only the finished JPEG (~50 KB instead of
 * ~1.4 MB) goes to Dart, which sends it to the computer.
 *
 * Measured on a Pixel 7: the previous path (camera plugin image stream →
 * Dart → native encoder) copied every raw frame through the UI thread twice,
 * which delayed trackpad messages on the same link by 25–100 ms.
 */
class NativeCamera(
    private val activity: FlutterActivity,
    private val textures: TextureRegistry,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val methods = MethodChannel(messenger, "rabt/camera")
    private val frames = BasicMessageChannel(messenger, "rabt/camera/frames", BinaryCodec.INSTANCE)
    private val main = Handler(Looper.getMainLooper())

    /** Receives frames from CameraX; does the rotate/crop pass. */
    private val analyzer = Executors.newSingleThreadExecutor { r ->
        Thread({
            Process.setThreadPriority(Process.THREAD_PRIORITY_DISPLAY)
            r.run()
        }, "rabt-camera")
    }

    /** JPEG compression, two frames at a time to keep 30 fps. */
    private val encoders = Executors.newFixedThreadPool(MAX_IN_FLIGHT) { r ->
        Thread({
            Process.setThreadPriority(Process.THREAD_PRIORITY_DISPLAY)
            r.run()
        }, "rabt-encoder")
    }

    private var provider: ProcessCameraProvider? = null
    private var texture: TextureRegistry.SurfaceTextureEntry? = null

    @Volatile private var params = Params()
    @Volatile private var sensor = 0
    private val inFlight = AtomicInteger(0)
    private val seq = AtomicLong(0)
    private val lastSent = AtomicLong(0)
    @Volatile private var lastFrameNs = 0L

    // Reused per frame on the analyzer thread (no per-frame garbage).
    private var yArr = ByteArray(0)
    private var uArr = ByteArray(0)
    private var vArr = ByteArray(0)
    private var blackJpeg: ByteArray? = null
    private var blackSize = 0 to 0

    data class Params(
        val rotation: Int = 0,
        val mirror: Boolean = false,
        val quality: Int = 72,
        val aspect: Double = 9.0 / 16,
        val hidden: Boolean = false,
        val fps: Int = 30,
        /** Frames go nowhere while the camera has no link to the computer. */
        val sending: Boolean = false,
    )

    init {
        methods.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "info" -> info(result)
            "start" -> start(
                call.argument<Boolean>("front") ?: true,
                call.argument<Boolean>("hd") ?: false,
                result,
            )
            "configure" -> {
                params = Params(
                    rotation = call.argument<Int>("rotation") ?: 0,
                    mirror = call.argument<Boolean>("mirror") ?: false,
                    quality = call.argument<Int>("quality") ?: 72,
                    aspect = call.argument<Double>("aspect") ?: (9.0 / 16),
                    hidden = call.argument<Boolean>("hidden") ?: false,
                    fps = (call.argument<Int>("fps") ?: 30).coerceIn(1, 60),
                    sending = call.argument<Boolean>("sending") ?: false,
                )
                result.success(null)
            }
            "stop" -> {
                stop()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun info(result: MethodChannel.Result) {
        val future = ProcessCameraProvider.getInstance(activity)
        future.addListener({
            try {
                val p = future.get()
                result.success(
                    mapOf(
                        "front" to p.hasCamera(CameraSelector.DEFAULT_FRONT_CAMERA),
                        "back" to p.hasCamera(CameraSelector.DEFAULT_BACK_CAMERA),
                    ),
                )
            } catch (e: Exception) {
                result.error("camera", e.message, null)
            }
        }, ContextCompat.getMainExecutor(activity))
    }

    private fun start(front: Boolean, hd: Boolean, result: MethodChannel.Result) {
        val future = ProcessCameraProvider.getInstance(activity)
        future.addListener({
            try {
                val p = future.get()
                provider = p
                p.unbindAll()
                texture?.release()
                val tex = textures.createSurfaceTexture()
                texture = tex

                val wanted = if (hd) Size(1920, 1080) else Size(1280, 720)
                val resolution = ResolutionSelector.Builder()
                    .setResolutionStrategy(
                        ResolutionStrategy(wanted, ResolutionStrategy.FALLBACK_RULE_CLOSEST_HIGHER_THEN_LOWER),
                    )
                    .build()
                val preview = Preview.Builder()
                    .setResolutionSelector(resolution)
                    .setTargetFrameRate(Range(30, 30))
                    .build()
                preview.setSurfaceProvider(ContextCompat.getMainExecutor(activity)) { req ->
                    val st = tex.surfaceTexture()
                    st.setDefaultBufferSize(req.resolution.width, req.resolution.height)
                    val surface = Surface(st)
                    // How the preview must be turned to look upright. Flutter
                    // already applies part of it through the texture's
                    // transform on some phones, so Dart uses this value
                    // rather than guessing from the sensor.
                    req.setTransformationInfoListener(ContextCompat.getMainExecutor(activity)) { info ->
                        methods.invokeMethod(
                            "previewTransform",
                            mapOf(
                                "cameraTransform" to info.hasCameraTransform(),
                                "mirroring" to info.isMirroring,
                            ),
                        )
                    }
                    req.provideSurface(surface, ContextCompat.getMainExecutor(activity)) { surface.release() }
                }
                val analysis = ImageAnalysis.Builder()
                    .setResolutionSelector(resolution)
                    // Drop frames we can't keep up with instead of queueing them.
                    .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
                    .setOutputImageFormat(ImageAnalysis.OUTPUT_IMAGE_FORMAT_YUV_420_888)
                    .build()
                analysis.setAnalyzer(analyzer, ::analyze)

                var selector = if (front) CameraSelector.DEFAULT_FRONT_CAMERA else CameraSelector.DEFAULT_BACK_CAMERA
                if (!p.hasCamera(selector)) {
                    selector = if (front) CameraSelector.DEFAULT_BACK_CAMERA else CameraSelector.DEFAULT_FRONT_CAMERA
                }
                val cam = p.bindToLifecycle(activity, selector, preview, analysis)
                sensor = cam.cameraInfo.sensorRotationDegrees
                val res = preview.resolutionInfo?.resolution ?: wanted
                result.success(
                    mapOf(
                        "textureId" to tex.id(),
                        "width" to res.width,
                        "height" to res.height,
                        "sensor" to sensor,
                        "front" to (selector == CameraSelector.DEFAULT_FRONT_CAMERA),
                    ),
                )
            } catch (e: Exception) {
                result.error("camera", e.message, null)
            }
        }, ContextCompat.getMainExecutor(activity))
    }

    fun stop() {
        params = params.copy(sending = false)
        provider?.unbindAll()
        texture?.release()
        texture = null
    }

    fun dispose() {
        stop()
        analyzer.shutdown()
        encoders.shutdown()
    }

    private fun analyze(image: ImageProxy) {
        try {
            val p = params
            if (!p.sending) return
            val now = System.nanoTime()
            // Hidden video keeps the stream alive with a few black frames.
            val fps = if (p.hidden) 6 else p.fps
            // Small tolerance so a 30 fps camera isn't throttled to 15 by jitter.
            if (now - lastFrameNs < 1_000_000_000L / fps - 4_000_000L) return
            if (inFlight.get() >= MAX_IN_FLIGHT) return
            lastFrameNs = now
            val n = seq.incrementAndGet()
            if (p.hidden) {
                val (w, h) = FrameEncoder.outputSize(image.width, image.height, (sensor + p.rotation) % 360, p.aspect)
                val jpeg = black(w, h)
                inFlight.incrementAndGet()
                deliver(n, jpeg)
                return
            }
            val planes = image.planes
            yArr = copyPlane(planes[0].buffer, yArr)
            uArr = copyPlane(planes[1].buffer, uArr)
            vArr = copyPlane(planes[2].buffer, vArr)
            val nv21 = FrameEncoder.toNv21(
                y = yArr, u = uArr, v = vArr,
                width = image.width, height = image.height,
                yStride = planes[0].rowStride,
                uvStride = planes[1].rowStride,
                uvPixelStride = planes[1].pixelStride,
                rotation = (sensor + p.rotation) % 360,
                mirror = p.mirror,
                aspect = p.aspect,
            )
            inFlight.incrementAndGet()
            encoders.execute {
                val jpeg = FrameEncoder.compress(nv21, p.quality)
                deliver(n, jpeg)
            }
        } catch (e: Exception) {
            // A bad frame is skipped; the next one is a fresh start.
        } finally {
            image.close()
        }
    }

    /** Sends the newest frame to Dart; one older than one already sent is dropped. */
    private fun deliver(n: Long, jpeg: ByteArray) {
        if (n < lastSent.get()) {
            inFlight.decrementAndGet()
            return
        }
        lastSent.set(n)
        // The messenger reads the length from the buffer's position.
        val buf = ByteBuffer.allocateDirect(jpeg.size)
        buf.put(jpeg)
        main.post {
            // The reply means Dart has handed the frame to the socket.
            frames.send(buf) { inFlight.decrementAndGet() }
        }
    }

    private fun black(w: Int, h: Int): ByteArray {
        blackJpeg?.let { if (blackSize == (w to h)) return it }
        val nv21 = ByteArray(w * h * 3 / 2)
        java.util.Arrays.fill(nv21, w * h, nv21.size, 128.toByte())
        val jpeg = FrameEncoder.compress(FrameEncoder.Nv21(nv21, w, h), 50)
        blackJpeg = jpeg
        blackSize = w to h
        return jpeg
    }

    private fun copyPlane(src: ByteBuffer, reuse: ByteArray): ByteArray {
        val b = src.duplicate()
        b.rewind()
        val arr = if (reuse.size == b.remaining()) reuse else ByteArray(b.remaining())
        b.get(arr)
        return arr
    }

    companion object {
        const val MAX_IN_FLIGHT = 2
    }
}

/** Rotates, mirrors and crops a YUV 4:2:0 frame into NV21, then compresses
 *  it with the platform JPEG encoder. */
object FrameEncoder {
    class Nv21(val data: ByteArray, val width: Int, val height: Int)

    /** Output size after rotating and cropping to [aspect] (width / height). */
    fun outputSize(width: Int, height: Int, rotation: Int, aspect: Double): Pair<Int, Int> {
        val swapped = rotation % 180 != 0
        val rw = if (swapped) height else width
        val rh = if (swapped) width else height
        var cw = rw
        var ch = rh
        if (aspect > 0) {
            if (rw.toDouble() / rh > aspect) cw = (rh * aspect).toInt() else ch = (rw / aspect).toInt()
        }
        // NV21 needs even dimensions.
        return (cw and 1.inv()) to (ch and 1.inv())
    }

    /**
     * One pass over the output. For a fixed output row the source position
     * moves by a constant step per output pixel, so the inner loops are a
     * plain add instead of per-pixel rotation math.
     */
    fun toNv21(
        y: ByteArray, u: ByteArray, v: ByteArray,
        width: Int, height: Int,
        yStride: Int, uvStride: Int, uvPixelStride: Int,
        rotation: Int, mirror: Boolean, aspect: Double,
    ): Nv21 {
        val swapped = rotation % 180 != 0
        val rw = if (swapped) height else width
        val rh = if (swapped) width else height
        val (ow, oh) = outputSize(width, height, rotation, aspect)
        val cx = (rw - ow) / 2
        val cy = (rh - oh) / 2
        val out = ByteArray(ow * oh * 3 / 2)

        // Source (sx, sy) of the output pixel at column 0 of row oy, and how
        // it moves per output column.
        val dr = if (mirror) -1 else 1
        fun origin(oy: Int): IntArray {
            val rx = (if (mirror) ow - 1 else 0) + cx
            val ry = oy + cy
            return when (rotation) {
                90 -> intArrayOf(ry, height - 1 - rx, 0, -dr)
                180 -> intArrayOf(width - 1 - rx, height - 1 - ry, -dr, 0)
                270 -> intArrayOf(width - 1 - ry, rx, 0, dr)
                else -> intArrayOf(rx, ry, dr, 0)
            }
        }

        var o = 0
        for (oy in 0 until oh) {
            val (sx, sy, dx, dy) = origin(oy)
            var idx = sy * yStride + sx
            val step = dy * yStride + dx
            for (ox in 0 until ow) {
                out[o++] = y[idx]
                idx += step
            }
        }
        for (oy in 0 until oh step 2) {
            val (sx, sy, dx, dy) = origin(oy)
            var idx = (sy shr 1) * uvStride + (sx shr 1) * uvPixelStride
            val step = dy * uvStride + dx * uvPixelStride
            val last = minOf(u.size, v.size) - 1
            for (ox in 0 until ow step 2) {
                val i = idx.coerceIn(0, last)
                out[o++] = v[i]
                out[o++] = u[i]
                idx += step
            }
        }
        return Nv21(out, ow, oh)
    }

    fun compress(f: Nv21, quality: Int): ByteArray {
        val bos = ByteArrayOutputStream(f.width * f.height / 4)
        YuvImage(f.data, ImageFormat.NV21, f.width, f.height, null)
            .compressToJpeg(Rect(0, 0, f.width, f.height), quality, bos)
        return bos.toByteArray()
    }
}
