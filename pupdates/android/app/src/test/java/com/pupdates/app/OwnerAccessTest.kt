package com.pupdates.app

import android.content.Intent
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class OwnerAccessTest {
    @org.junit.Before fun coldStart() { OwnerAccess.endSession() }
    @org.junit.After fun cleanup() { OwnerAccess.endSession() }

    @Test fun startupUsesProductionServices() {
        assertEquals("https://eclipse-control-center.meowjaelol.workers.dev", OwnerAccess.ORIGIN)
        val assets = org.robolectric.RuntimeEnvironment.getApplication().assets
        val entry = assets.open("control/index.html").bufferedReader().use { it.readText() }
        val script = entry.substringAfter("src=\"./chunks/").substringBefore('"')
        val login = assets.open("control/chunks/$script").bufferedReader().use { it.readText() }
        assertTrue(login.contains("https://mpvauztxtypnxsizujhz.supabase.co"))
        assertFalse(login.contains("prod.lovable.cloud"))
        assertFalse(login.contains("eclipsedmoments.lovable.app"))
    }

    @Test fun onlyAnExplicitVerifiedOwnerCanEnter() {
        assertTrue(OwnerAccess.checkOwner(JSONObject()).isNotEmpty())
        assertTrue(OwnerAccess.checkOwner(JSONObject().put("auraOwner", true)).isNotEmpty())
        assertTrue(OwnerAccess.checkOwner(JSONObject().put("auraOwner", false).put("mobileOwner", true)).isNotEmpty())
        assertTrue(OwnerAccess.checkOwner(JSONObject().put("auraOwner", true).put("mobileOwner", true)).isEmpty())
    }

    @Test fun sharedFilesMustWaitForStartupAuthentication() {
        val share = Intent(Intent.ACTION_SEND).putExtra(Intent.EXTRA_TEXT, "sample")
        val activity = Robolectric.buildActivity(MainActivity::class.java, share).setup().get()
        assertFalse("Cold launch must stay locked until the owner signs in", OwnerAccess.active)
        val login = requireNotNull(shadowOf(activity).nextStartedActivityForResult) {
            "A shared file must first open the owner authentication activity"
        }
        assertEquals(ControlActivity::class.java.name, login.intent.component!!.className)
        assertTrue(login.intent.getBooleanExtra("unlock", false))
        assertEquals(OwnerAccess.REQUEST, login.requestCode)
        assertFalse(OwnerAccess.active)
        val field = MainActivity::class.java.getDeclaredField("opened").apply { isAccessible = true }
        assertFalse(field.getBoolean(activity))
        OwnerAccess.begin()
        val result = MainActivity::class.java.getDeclaredMethod(
            "onActivityResult", Integer.TYPE, Integer.TYPE, Intent::class.java
        ).apply { isAccessible = true }
        result.invoke(activity, login.requestCode, android.app.Activity.RESULT_OK, Intent())
        assertTrue(field.getBoolean(activity))
        OwnerAccess.lock(activity)
        assertFalse(OwnerAccess.active)
    }
}
