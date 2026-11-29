package com.wptoflutter.wp_flutter_app

import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var launchStatusBarApplied = false
    private var startupSound: MediaPlayer? = null
    private var startupSoundAttempted = false

    private fun playStartupSound() {
        if (startupSoundAttempted || !hasWindowFocus()) return
        startupSoundAttempted = true
        val audio = getSystemService(AudioManager::class.java) ?: return
        if (audio.ringerMode != AudioManager.RINGER_MODE_NORMAL || audio.isMusicActive) return

        val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val player = MediaPlayer.create(this, R.raw.wptf_startup_chime, attributes, 0) ?: return
        startupSound = player
        player.setOnCompletionListener { stopStartupSound() }
        player.setOnErrorListener { _, _, _ ->
            stopStartupSound()
            true
        }
        try {
            player.start()
        } catch (failure: IllegalStateException) {
            stopStartupSound()
        }
    }

    private fun stopStartupSound() {
        startupSound?.release()
        startupSound = null
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (!hasFocus) stopStartupSound()
    }

    override fun onPause() {
        stopStartupSound()
        super.onPause()
    }

    @Suppress("DEPRECATION")
    override fun onPostResume() {
        super.onPostResume()
        if (launchStatusBarApplied) return
        launchStatusBarApplied = true
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.VANILLA_ICE_CREAM) {
            window.statusBarColor = getColor(R.color.launch_background)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isStatusBarContrastEnforced = false
        }
        WindowCompat.getInsetsController(window, window.decorView).isAppearanceLightStatusBars =
            resources.getBoolean(R.bool.launch_status_bar_dark_icons)
    }

    // تنظیم ۲۴ | اشتراک‌گذاری محصول | شیت بومی سیستم (ACTION_SEND + chooser)
    // بدون هیچ پکیج خارجی | خروجی false یعنی شیت باز نشد تا فلاتر فالبک
    // کپی به کلیپ‌بورد را اجرا کند.
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "wptf_startup_sound",
        ).setMethodCallHandler { call, result ->
            if (call.method == "play") {
                playStartupSound()
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "wptf_share",
        ).setMethodCallHandler { call, result ->
            if (call.method == "shareText") {
                try {
                    val text = call.argument<String>("text") ?: ""
                    val title = call.argument<String>("title") ?: ""
                    val intent = Intent(Intent.ACTION_SEND).apply {
                        type = "text/plain"
                        putExtra(Intent.EXTRA_TEXT, text)
                        if (title.isNotEmpty()) {
                            putExtra(Intent.EXTRA_SUBJECT, title)
                        }
                    }
                    val chooser = Intent.createChooser(
                        intent,
                        title.ifEmpty { "اشتراک‌گذاری" },
                    )
                    startActivity(chooser)
                    result.success(true)
                } catch (e: Exception) {
                    result.success(false)
                }
            } else {
                result.notImplemented()
            }
        }
    }
}
