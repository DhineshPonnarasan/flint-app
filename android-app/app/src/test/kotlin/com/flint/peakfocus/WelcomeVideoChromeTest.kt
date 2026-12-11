package com.flint.peakfocus

import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.flint.peakfocus.core.common.theme.FlintTheme
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

/**
 * The Golden Hour welcome chrome is native UI over the video: every line of
 * copy is readable exactly once (no merged duplicate description on the mark)
 * and Begin reaches its callback.
 */
@RunWith(AndroidJUnit4::class)
@Config(sdk = [34], qualifiers = "w360dp-h640dp-mdpi")
class WelcomeVideoChromeTest {
    @get:Rule val compose = createComposeRule()

    @Test fun `chrome shows each line once and Begin invokes the callback`() {
        var began = 0
        compose.setContent {
            FlintTheme {
                WelcomeVideoChrome(onBegin = { began++ })
            }
        }

        compose.onNodeWithText("Flint").assertIsDisplayed()
        compose.onNodeWithText("Make time for what matters.").assertIsDisplayed()
        compose.onNodeWithText("No account  ·  No analytics  ·  Every feature free").assertIsDisplayed()
        compose.onNodeWithText("Open source · built in the open").assertIsDisplayed()
        compose
            .onNodeWithContentDescription(
                "Flint. Make time for what matters. No account, no analytics, every feature free. Open source, built in the open.",
                substring = true,
            )
            .assertDoesNotExist()

        compose.onNodeWithText("Begin").assertIsDisplayed().assertIsEnabled().performClick()
        assertEquals(1, began)
    }
}
