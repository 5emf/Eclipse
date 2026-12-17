package com.pupdates.app

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Bundle
import android.view.WindowManager
import android.webkit.*
import java.io.ByteArrayInputStream

/** Editors are APK assets. Only APIs and content (images, fonts, etc.) use the network. */
class ControlActivity : Activity() {
    private lateinit var panel: WebView
    private var pending: ValueCallback<Array<Uri>>? = null
    private val origin = OwnerAccess.ORIGIN
    private var unlocking = false
    private inner class OwnerBridge {
        @JavascriptInterface fun verify(token: String): String {
            if (!unlocking) return "Already open"
            val denial = OwnerAccess.verify(token)
            if (denial.isEmpty()) runOnUiThread {
                if (!isFinishing && !isDestroyed && unlocking) {
                    OwnerAccess.begin()
                    setResult(RESULT_OK)
                    finish()
                }
            }
            return denial
        }
        @JavascriptInterface fun signOut() {
            runOnUiThread { if (!unlocking && !isDestroyed) OwnerAccess.lock(this@ControlActivity) }
        }
    }
    private val filePattern = Regex("index\\.html|chunks/[a-zA-Z0-9_-]+\\.(?:js|css)")
    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(saved: Bundle?) {
        super.onCreate(saved)
        unlocking = intent.getBooleanExtra("unlock", false)
        if (!unlocking && !OwnerAccess.protect(this)) return
        window.setFlags(WindowManager.LayoutParams.FLAG_SECURE, WindowManager.LayoutParams.FLAG_SECURE)
        panel = WebView(this)
        panel.setBackgroundColor(Color.rgb(11,9,18))
        setContentView(panel)
        panel.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            allowFileAccess = false
            allowContentAccess = false
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
        }
        panel.addJavascriptInterface(OwnerBridge(), "EclipseOwner")
        panel.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest) = request.isForMainFrame
            override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? {
                val url = request.url.toString()
                if (!url.startsWith("$origin/mobile/")) {
                    if (!request.isForMainFrame && request.url.scheme == "https") return null
                    return WebResourceResponse("text/plain","UTF-8",ByteArrayInputStream(byteArrayOf()))
                }
                val path = url.substringAfter("/mobile/").substringBefore('#').substringBefore('?')
                if (path == "glove.png") return WebResourceResponse("image/png",null,
                    resources.openRawResource(R.drawable.kh_glove))
                if (path == "KHMenuBold.ttf" || path == "KHGummi.ttf")
                    return WebResourceResponse("font/ttf",null,assets.open("khfonts/$path"))
                if (!filePattern.matches(path)) return WebResourceResponse("text/plain","UTF-8",null)
                val type = when (path.substringAfterLast('.')) {
                    "js" -> "text/javascript"
                    "css" -> "text/css"
                    else -> "text/html"
                }
                val stream = runCatching { assets.open("control/$path") }.getOrNull()
                return WebResourceResponse(type,"UTF-8",stream).apply {
                    responseHeaders = mapOf("Content-Security-Policy" to
                        "default-src 'none'; script-src 'self'; img-src https: data: blob:; style-src 'self' 'unsafe-inline' https://fonts.googleapis.com; font-src 'self' https: data:; connect-src https:; worker-src blob:; media-src blob: https:; base-uri 'none'; form-action 'none'")
                }
            }
        }
        panel.webChromeClient = object : WebChromeClient() {
            override fun onShowFileChooser(view: WebView, callback: ValueCallback<Array<Uri>>, params: FileChooserParams): Boolean {
                pending?.onReceiveValue(null)
                pending = callback
                try {
                    startActivityForResult(params.createIntent(), 10)
                } catch (_: android.content.ActivityNotFoundException) {
                    pending = null
                    return false
                }
                return true
            }
        }
        val tab = if (unlocking) "unlock" else if (intent.getBooleanExtra("trades", false)) "trades" else "credits"
        val skin = if (intent.getBooleanExtra("kh",true)) "kh" else "standard"
        panel.loadUrl("$origin/mobile/index.html?skin=$skin#$tab")
    }
    override fun onActivityResult(code: Int, result: Int, data: Intent?) {
        super.onActivityResult(code,result,data)
        if (code == 10) {
            val uris = WebChromeClient.FileChooserParams.parseResult(result,data)
            pending?.onReceiveValue(uris?.filter { it.scheme == "content" }?.toTypedArray())
            pending = null
        }
    }
    @Deprecated("Keep compatibility with Android 8")
    override fun onBackPressed() {
        if (unlocking) { finish(); return }
        android.app.AlertDialog.Builder(this).setMessage("Close Eclipse control? Unsaved edits will be lost.")
            .setPositiveButton("Close") { _,_ -> finish() }.setNegativeButton("Stay",null).show()
    }
    override fun onDestroy() {
        pending?.onReceiveValue(null)
        OwnerAccess.leave(this)
        if (::panel.isInitialized) {
            panel.removeJavascriptInterface("EclipseOwner")
            panel.destroy()
        }
        super.onDestroy()
    }
}
