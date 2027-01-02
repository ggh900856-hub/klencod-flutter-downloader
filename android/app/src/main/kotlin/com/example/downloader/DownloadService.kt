package com.example.downloader

import android.app.*
import android.content.ContentValues
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.*
import android.provider.MediaStore
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import java.io.File
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.Executors

class Item(val id: Int, val url: String, val quality: Int) {
    @Volatile var status = "waiting"
    @Volatile var progress = 0
    @Volatile var error = ""
    fun toMap() = mapOf(
        "id" to id, "url" to url, "quality" to quality,
        "status" to status, "progress" to progress, "error" to error
    )
}

class DownloadService : Service() {
    companion object {
        val items = CopyOnWriteArrayList<Item>()
        private var updated = false
    }

    private val queue = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private lateinit var wakeLock: PowerManager.WakeLock

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel("dl", "التنزيل", NotificationManager.IMPORTANCE_LOW)
        )
        wakeLock = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "downloader:queue")
        wakeLock.acquire(6 * 60 * 60 * 1000L)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val note = notification("جاري التجهيز", 0)
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(1, note, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            startForeground(1, note)
        }

        val quality = intent?.getIntExtra("quality", 0) ?: 0
        intent?.getStringArrayListExtra("links")?.forEach { url ->
            val item = Item(items.size + 1, url, quality)
            items.add(item)
            queue.execute { download(item) }
        }
        val retryId = intent?.getIntExtra("retry", -1) ?: -1
        items.find { it.id == retryId && it.status == "failed" }?.let { item ->
            item.status = "waiting"
            queue.execute { download(item) }
        }
        stopIfIdle()
        return START_NOT_STICKY
    }

    private fun download(item: Item) {
        item.status = "running"
        item.progress = 0
        val dir = File(cacheDir, "dl/${item.id}")
        try {
            dir.deleteRecursively()
            dir.mkdirs()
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

            val request = YoutubeDLRequest(item.url)
            request.addOption("--no-playlist")
            request.useCookies(applicationContext, item.url)
            request.addOption("-f", "bv*+ba/b")
            val res = if (item.quality == 0) "res" else "res:${item.quality}"
            request.addOption("-S", "$res,vcodec:h264,ext:mp4:m4a")
            request.addOption("--merge-output-format", "mp4")
            request.addOption("--remux-video", "mp4")
            request.addOption("-o", "${dir.absolutePath}/%(id)s.%(ext)s")

            var last = -1
            YoutubeDL.getInstance().execute(request, "item${item.id}") { p, _, _ ->
                val percent = p.toInt().coerceIn(0, 100)
                if (percent != last) {
                    last = percent
                    item.progress = percent
                    getSystemService(NotificationManager::class.java).notify(
                        1, notification("مقطع ${item.id} من ${items.size}", percent)
                    )
                }
            }

            val files = dir.listFiles().orEmpty()
            if (files.isEmpty()) throw Exception("مفيش ملف نزل")
            files.forEach { save(it) }
            item.status = "done"
        } catch (e: Throwable) {
            item.error = e.message?.trim()?.lines()?.last() ?: "خطأ غير معروف"
            item.status = "failed"
        } finally {
            dir.deleteRecursively()
            main.post { stopIfIdle() }
        }
    }

    private fun save(file: File) {
        val values = ContentValues().apply {
            put(MediaStore.Video.Media.DISPLAY_NAME, file.name)
            put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
            put(MediaStore.Video.Media.RELATIVE_PATH, "Movies/Downloader")
        }
        val uri = contentResolver.insert(
            MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values
        ) ?: throw Exception("مش قادر أحفظ الملف")
        contentResolver.openOutputStream(uri)!!.use { out ->
            file.inputStream().use { it.copyTo(out) }
        }
    }

    private fun notification(text: String, progress: Int): Notification =
        Notification.Builder(this, "dl")
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle("منزل المقاطع")
            .setContentText(text)
            .setProgress(100, progress, progress == 0)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            .build()

    private fun stopIfIdle() {
        if (items.none { it.status == "waiting" || it.status == "running" }) {
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
        }
    }

    override fun onDestroy() {
        queue.shutdown()
        if (wakeLock.isHeld) wakeLock.release()
        super.onDestroy()
    }
}