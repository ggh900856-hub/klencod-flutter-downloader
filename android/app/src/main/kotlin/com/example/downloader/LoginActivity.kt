package com.example.downloader

import android.app.Activity
import android.content.Context
import android.os.Bundle
import android.webkit.CookieManager
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Button
import android.widget.LinearLayout
import android.widget.Toast
import com.yausername.youtubedl_android.YoutubeDLRequest
import java.io.File

fun cookieFile(context: Context) = File(context.filesDir, "cookies.txt")

fun YoutubeDLRequest.useCookies(context: Context, url: String) {
    val file = cookieFile(context)
    val isX = url.contains("x.com/") || url.contains("twitter.com/")
    if (isX && file.exists()) addOption("--cookies", file.absolutePath)
}

class LoginActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val web = WebView(this)
        web.settings.javaScriptEnabled = true
        web.settings.domStorageEnabled = true
        web.webViewClient = WebViewClient()

        val done = Button(this)
        done.text = "دخلت حسابي، حفظ"
        done.setOnClickListener { save() }

        val layout = LinearLayout(this)
        layout.orientation = LinearLayout.VERTICAL
        layout.fitsSystemWindows = true
        layout.addView(done)
        layout.addView(web, LinearLayout.LayoutParams(-1, 0, 1f))
        setContentView(layout)
        web.loadUrl("https://x.com/i/flow/login")
    }

    private fun save() {
        val cookies = CookieManager.getInstance().getCookie("https://x.com") ?: ""
        if (!cookies.contains("auth_token=")) {
            Toast.makeText(this, "لسه ما سجلتش دخول", Toast.LENGTH_SHORT).show()
            return
        }
        val text = StringBuilder("# Netscape HTTP Cookie File\n")
        cookies.split(";").forEach { part ->
            val name = part.substringBefore("=").trim()
            val value = part.substringAfter("=", "").trim()
            for (domain in listOf(".x.com", ".twitter.com")) {
                text.append("$domain\tTRUE\t/\tTRUE\t2147483647\t$name\t$value\n")
            }
        }
        cookieFile(this).writeText(text.toString())
        finish()
    }
}