package com.example.downloader

import android.Manifest
import android.content.Intent
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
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
                    else -> result.notImplemented()
                }
            }
    }
}