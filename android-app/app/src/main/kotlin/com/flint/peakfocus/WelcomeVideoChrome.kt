package com.flint.peakfocus

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.flint.peakfocus.core.common.theme.FlintPalette
import com.flint.peakfocus.core.common.ui.EmberButton
import com.flint.peakfocus.core.common.ui.FlintMark

/**
 * Native, interactive Flint chrome shown over the moving landscape.
 * There is no second copy of this content in the video layer.
 */
@Composable
fun WelcomeVideoChrome(onBegin: () -> Unit) {
    // Safe-drawing insets shrink the measured area first, so the proportional
    // offsets below position the chrome inside the system bars at any size.
    // The mark is decorative: the heading and tagline below carry the copy.
    BoxWithConstraints(
        Modifier
            .fillMaxSize()
            .padding(WindowInsets.safeDrawing.asPaddingValues()),
    ) {
        val h = maxHeight
        val w = maxWidth
        Box(
            Modifier
                .align(Alignment.TopCenter)
                .offset(y = h * 0.145f),
        ) {
            FlintMark(Modifier.size(38.dp))
        }
        Text(
            "Flint",
            style = MaterialTheme.typography.displaySmall.copy(fontSize = 44.sp),
            color = FlintPalette.Bone,
            textAlign = TextAlign.Center,
            modifier = Modifier
                .align(Alignment.TopCenter)
                .offset(y = h * 0.195f)
                .width(w * 0.8f)
                .semantics { heading() },
        )
        Text(
            "Make time for what matters.",
            style = MaterialTheme.typography.displaySmall.copy(
                fontSize = 19.sp,
                lineHeight = 28.sp,
                fontWeight = androidx.compose.ui.text.font.FontWeight.Normal,
            ),
            color = FlintPalette.SoftBone,
            textAlign = TextAlign.Center,
            modifier = Modifier
                .align(Alignment.TopCenter)
                .offset(y = h * 0.277f)
                .width(w * 0.9f),
        )
        Text(
            "No account  ·  No analytics  ·  Every feature free",
            style = MaterialTheme.typography.labelMedium.copy(fontSize = 12.sp),
            color = FlintPalette.Bone,
            textAlign = TextAlign.Center,
            modifier = Modifier
                .align(Alignment.TopCenter)
                .offset(y = h * 0.785f)
                .width(w),
        )
        Box(
            Modifier
                .align(Alignment.TopCenter)
                .offset(y = h * 0.825f)
                .width(w - 40.dp),
        ) {
            EmberButton("Begin", onBegin)
        }
        Text(
            "Open source · built in the open",
            style = MaterialTheme.typography.bodySmall.copy(fontSize = 12.sp),
            color = FlintPalette.Stone,
            textAlign = TextAlign.Center,
            modifier = Modifier
                .align(Alignment.TopCenter)
                .offset(y = h * 0.925f)
                .width(w),
        )
    }
}
