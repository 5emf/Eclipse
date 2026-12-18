package com.pupdates.app

import android.app.Activity
import android.content.Intent
import android.os.Binder
import android.os.Bundle
import android.view.WindowManager
import org.json.JSONObject
import java.net.URL
import java.util.WeakHashMap
import javax.net.ssl.HttpsURLConnection

/** An in-memory UI session. No password, token or unlock preference in native storage. */
internal object OwnerAccess {
    const val ORIGIN = "https://eclipse-control-center.meowjaelol.workers.dev"
    const val REQUEST = 8943
    private val windows = WeakHashMap<Activity, Boolean>()
    private var ticket: Binder? = null
    val active get() = ticket != null

    // Called on WebView's background interface thread. A page can request verification,
    // but only the server can identify the owner. Never follow a redirect with this header.
    fun verify(token: String): String {
        if (token.isBlank() || token.length > 16384 || token.any { it.isWhitespace() })
            return "Invalid sign-in. Please try again."
        return try {
            val c = URL("$ORIGIN/api/eclipse-github").openConnection() as HttpsURLConnection
            try {
                c.instanceFollowRedirects = false
                c.useCaches = false
                c.connectTimeout = 10000
                c.readTimeout = 15000
                c.requestMethod = "POST"
                c.doOutput = true
                c.setRequestProperty("Content-Type", "application/json")
                c.setRequestProperty("Authorization", "Bearer $token")
                c.outputStream.use { it.write("""{"action":"me"}""".toByteArray()) }
                when (c.responseCode) {
                    200 -> checkOwner(JSONObject(c.inputStream.bufferedReader().use { it.readText() }))
                    401, 403 -> "Use your Eclipse owner account."
                    else -> "Owner verification unavailable (HTTP ${c.responseCode}). Try again."
                }
            } finally { c.disconnect() }
        } catch (_: Exception) { "Could not verify ownership. Check your connection." }
    }

    internal fun checkOwner(me: JSONObject): String = when {
        !me.has("mobileOwner") -> "Android owner access is not enabled on the control server yet."
        me.opt("mobileOwner") == true && me.opt("auraOwner") == true -> ""
        else -> "This account is not the Eclipse mobile owner."
    }

    fun begin() { ticket = Binder() }
    fun protect(a: Activity): Boolean {
        a.window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        if (!active) { a.finish(); return false }
        windows[a] = true
        return true
    }
    fun leave(a: Activity) {
        windows.remove(a)
        if (a is MainActivity && a.isFinishing && windows.keys.none { it is MainActivity }) ticket = null
    }
    fun endSession() {
        ticket = null
        windows.clear()
    }
    fun lock(a: Activity) {
        val openWindows = windows.keys.toList()
        endSession()
        a.stopService(Intent(a, OverlayService::class.java))
        a.stopService(Intent(a, BotPresenceService::class.java))
        openWindows.forEach { it.finishAndRemoveTask() }
    }

    // EmuActivity lives in a private second process. A live binder, never a saved
    // boolean, ties its launch to the authenticated parent process.
    fun attach(intent: Intent): Intent = intent.putExtra("ownerLaunch", Bundle().apply {
        putBinder("ticket", ticket)
    })
}
