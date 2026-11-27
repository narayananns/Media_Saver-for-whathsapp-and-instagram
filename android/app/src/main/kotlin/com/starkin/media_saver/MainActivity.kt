package com.starkin.media_saver

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Receives text shared to the app from other apps (Instagram → Share →
 * Media Saver) and hands it to Flutter.
 *
 * - Cold start: Flutter asks for the launch text with `getInitialText`
 *   (returned once, then cleared so it is not processed twice).
 * - App already open: `onNewIntent` pushes the text with `onSharedText`.
 */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var initialText: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        initialText = sharedText(intent)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInitialText" -> {
                        result.success(initialText)
                        initialText = null
                    }
                    else -> result.notImplemented()
                }
            }
        }
        // Opens another installed app on its home screen, e.g. WhatsApp.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, APPS_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method != "launch") return@setMethodCallHandler result.notImplemented()
                val launch = call.argument<String>("package")
                    ?.let { packageManager.getLaunchIntentForPackage(it) }
                if (launch == null) {
                    result.success(false)
                } else {
                    startActivity(launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(true)
                }
            }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        sharedText(intent)?.let { channel?.invokeMethod("onSharedText", it) }
    }

    private fun sharedText(intent: Intent?): String? {
        if (intent?.action != Intent.ACTION_SEND) return null
        if (intent.type?.startsWith("text/") != true) return null
        return intent.getStringExtra(Intent.EXTRA_TEXT)?.takeIf { it.isNotBlank() }
    }

    companion object {
        private const val CHANNEL = "com.starkin.media_saver/share"
        private const val APPS_CHANNEL = "com.starkin.media_saver/apps"
    }
}
