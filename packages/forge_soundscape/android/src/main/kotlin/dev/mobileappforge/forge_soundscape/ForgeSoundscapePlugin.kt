package dev.mobileappforge.forge_soundscape

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.os.Build
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Channel `forge_soundscape`: "startService" ({channel, title, text, icon})
 * starts [PlaybackService] in the foreground, "stopService" stops it.
 * Starting fails with "notAllowed" when the system refuses a foreground
 * service, as Android 12 and later do for an app in the background, and
 * with "badArguments" when the app has no drawable named icon.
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

    /** The id of the app's drawable named [name]; 0 when it has none. */
    @SuppressLint("DiscouragedApi") // The app names its icon, as forge_notifications takes it.
    private fun drawable(name: String): Int = context.resources.getIdentifier(name, "drawable", context.packageName)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "startService" -> {
                val iconName = call.argument<String>("icon") ?: ""
                val icon = drawable(iconName)
                if (icon == 0) return result.error("badArguments", "No drawable $iconName", null)
                val intent = Intent(context, PlaybackService::class.java)
                    .putExtra(PlaybackService.CHANNEL, call.argument<String>("channel"))
                    .putExtra(PlaybackService.TITLE, call.argument<String>("title"))
                    .putExtra(PlaybackService.TEXT, call.argument<String>("text"))
                    .putExtra(PlaybackService.ICON, icon)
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
