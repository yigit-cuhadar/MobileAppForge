package dev.mobileappforge.forge_soundscape

import android.content.Context
import android.content.Intent
import android.os.Build
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Channel `forge_soundscape`: "startService" ({channel, title, text}) starts
 * [PlaybackService] in the foreground, "stopService" stops it. Starting
 * fails with "notAllowed" when the system refuses a foreground service,
 * as Android 12 and later do for an app in the background.
 */
class ForgeSoundscapePlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var context: Context
    private lateinit var channel: MethodChannel

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "forge_soundscape")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "startService" -> {
                val intent = Intent(context, PlaybackService::class.java)
                    .putExtra(PlaybackService.CHANNEL, call.argument<String>("channel"))
                    .putExtra(PlaybackService.TITLE, call.argument<String>("title"))
                    .putExtra(PlaybackService.TEXT, call.argument<String>("text"))
                try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        context.startForegroundService(intent)
                    } else {
                        context.startService(intent)
                    }
                    result.success(null)
                } catch (error: IllegalStateException) {
                    // ForegroundServiceStartNotAllowedException is one.
                    result.error("notAllowed", error.message, null)
                }
            }
            "stopService" -> {
                context.stopService(Intent(context, PlaybackService::class.java))
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }
}
