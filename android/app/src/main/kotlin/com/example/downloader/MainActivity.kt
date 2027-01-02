package com.example.downloader

import android.Manifest
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.webkit.CookieManager
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private var updated = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 33) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "downloader")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "info" -> info(call.argument<String>("url")!!, result)
                    "add" -> {
                        val links = call.argument<List<String>>("links")!!
                        startForegroundService(
                            Intent(this, DownloadService::class.java)
                                .putStringArrayListExtra("links", ArrayList(links))
                                .putExtra("quality", call.argument<Int>("quality")!!)
                        )
                        result.success(null)
                    }
                    "retry" -> {
                        startForegroundService(
                            Intent(this, DownloadService::class.java)
                                .putExtra("retry", call.argument<Int>("id")!!)
                        )
                        result.success(null)
                    }
                    "list" -> result.success(DownloadService.items.map { it.toMap() })
                    "logged" -> result.success(cookieFile(this).exists())
                    "login" -> {
                        startActivity(Intent(this, LoginActivity::class.java))
                        result.success(null)
                    }
                    "logout" -> {
                        cookieFile(this).delete()
                        CookieManager.getInstance().removeAllCookies(null)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun info(url: String, result: MethodChannel.Result) {
        thread {
            try {
                YoutubeDL.getInstance().init(applicationContext)
                FFmpeg.getInstance().init(applicationContext)
                if (!updated) {
                    try {
                        YoutubeDL.getInstance()
                            .updateYoutubeDL(applicationContext, YoutubeDL.UpdateChannel.STABLE)
                        updated = true
                    } catch (_: Exception) {
                    }
                }
                val request = YoutubeDLRequest(url)
                request.addOption("--no-playlist")
                request.useCookies(applicationContext, url)
                val video = YoutubeDL.getInstance().getInfo(request)

                val sizes = sortedMapOf<Int, Long>(reverseOrder())
                video.formats?.forEach { f ->
                    val q = minOf(f.width, f.height)
                    if (q <= 0) return@forEach
                    var size = if (f.fileSize > 0) f.fileSize else f.fileSizeApproximate
                    if (size <= 0) size = f.tbr.toLong() * 125 * video.duration.toLong()
                    sizes[q] = maxOf(sizes[q] ?: 0L, size)
                }
                val data = mapOf(
                    "thumbnail" to video.thumbnail,
                    "options" to sizes.map { mapOf("q" to it.key, "size" to it.value) }
                )
                runOnUiThread { result.success(data) }
            } catch (e: Throwable) {
                val message = e.message?.trim()?.lines()?.last()
                runOnUiThread { result.error("info", message, null) }
            }
        }
    }
}