package io.github.omertemo.gitstreak

import android.content.Context
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith

/** Runs on a device because the Android Keystore doesn't exist in local unit tests. */
@RunWith(AndroidJUnit4::class)
class TokenVaultTest {
    private val prefs = InstrumentationRegistry.getInstrumentation().targetContext
        .getSharedPreferences("vault-test", Context.MODE_PRIVATE)
    private val vault = TokenVault(prefs)

    @After fun clear() = vault.clear()

    @Test fun roundTrip() {
        vault.save("ghp_example")
        assertEquals("ghp_example", TokenVault(prefs).load())
        assertFalse("stored in plain text", prefs.all.values.any { "ghp_example" in it.toString() })
        vault.clear()
        assertFalse(vault.hasToken)
        assertNull(vault.load())
    }

    @Test fun unreadableDataMeansNoToken() {
        prefs.edit().putString("token", "AAAA").commit()
        assertNull(vault.load())
    }
}
