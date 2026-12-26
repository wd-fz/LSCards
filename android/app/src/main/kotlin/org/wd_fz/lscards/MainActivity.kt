package org.wd_fz.lscards

import android.os.Build
import android.os.Bundle
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    private var keyboardVisible = false
    private val restoreFullscreen = Runnable {
        if (hasWindowFocus() && !keyboardVisible) enterGameMode()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enterGameMode()
        // Android may restore the navigation bar after editing a room code or
        // a card. Wait out the system's IME cooldown without intercepting insets.
        val decor = window.decorView
        decor.viewTreeObserver.addOnGlobalLayoutListener {
            val visible = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                decor.rootWindowInsets?.isVisible(WindowInsets.Type.ime()) == true
            } else {
                val frame = android.graphics.Rect()
                decor.getWindowVisibleDisplayFrame(frame)
                decor.height - frame.bottom > decor.height / 4
            }
            if (visible != keyboardVisible) {
                keyboardVisible = visible
                decor.removeCallbacks(restoreFullscreen)
                if (!visible) decor.postDelayed(restoreFullscreen, 1100L)
            }
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus && !keyboardVisible) enterGameMode()
    }

    override fun onPostResume() {
        super.onPostResume()
        if (!keyboardVisible) enterGameMode()
    }

    @Suppress("DEPRECATION")
    private fun enterGameMode() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            window.setDecorFitsSystemWindows(false)
            window.insetsController?.apply {
                systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                hide(WindowInsets.Type.systemBars())
            }
        } else {
            window.decorView.systemUiVisibility = View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY or
                View.SYSTEM_UI_FLAG_LAYOUT_STABLE or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or
                View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION or View.SYSTEM_UI_FLAG_FULLSCREEN or
                View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
        }
    }

    override fun onDestroy() {
        window.decorView.removeCallbacks(restoreFullscreen)
        super.onDestroy()
    }
}
