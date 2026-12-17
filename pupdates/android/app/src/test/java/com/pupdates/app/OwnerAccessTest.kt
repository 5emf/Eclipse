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
    @Test fun onlyAnExplicitVerifiedOwnerCanEnter() {
        assertTrue(OwnerAccess.checkOwner(JSONObject()).isNotEmpty())
        assertTrue(OwnerAccess.checkOwner(JSONObject().put("auraOwner", true)).isNotEmpty())
        assertTrue(OwnerAccess.checkOwner(JSONObject().put("auraOwner", false).put("mobileOwner", true)).isNotEmpty())
        assertTrue(OwnerAccess.checkOwner(JSONObject().put("auraOwner", true).put("mobileOwner", true)).isEmpty())
    }

    @Test fun sharedFilesMustWaitForStartupAuthentication() {
        val share = Intent(Intent.ACTION_SEND).putExtra(Intent.EXTRA_TEXT, "sample")
        val activity = Robolectric.buildActivity(MainActivity::class.java, share).setup().get()
        val login = shadowOf(activity).nextStartedActivityForResult
        assertEquals(ControlActivity::class.java.name, login.intent.component!!.className)
        assertTrue(login.intent.getBooleanExtra("unlock", false))
        assertEquals(OwnerAccess.REQUEST, login.requestCode)
        assertFalse(OwnerAccess.active)
        val field = MainActivity::class.java.getDeclaredField("opened").apply { isAccessible = true }
        assertFalse(field.getBoolean(activity))
        OwnerAccess.begin()
        shadowOf(activity).receiveResult(login.intent, android.app.Activity.RESULT_OK, Intent())
        assertTrue(field.getBoolean(activity))
        OwnerAccess.lock(activity)
        assertFalse(OwnerAccess.active)
    }
}
