package dev.mobileappforge.forge_night_capture

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.Application
import android.content.Context
import android.content.pm.PackageManager
import android.os.Bundle
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry

/**
 * Channel `forge_night_capture` on Android, as on iOS: "microphoneGranted",
 * "requestMicrophone", "start" ({folder, notification: {channel, title,
 * text}}), "stop", "setSoundsMuted" ({muted}), "status", "soundLabels",
 * "setSoundModel" ({id, path}, or none), "classify" ({logPath}), "listen"
 * ({id}) and "cancel" ({id}). Failures carry the codes of Dart's
 * `NightCaptureError`. Android has no sound model yet: "soundLabels" is
 * empty, "setSoundModel" is kept for none, and every sound is written as
 * unclassified noise.
 *
 * While listening it calls Dart's "heard" ({id, level}: no kinds, as
 * there is no classifier) and, if the
 * listening stops on its own, "listenEnded" ({id, code, message}). Dart
 * answers "heard" with true only for a listening it still has: any other
 * answer (an engine after a hot restart, a cancelled id) stops the
 * listening.
 */
class ForgeNightCapturePlugin :
    FlutterPlugin,
    ActivityAware,
    MethodChannel.MethodCallHandler,
    PluginRegistry.RequestPermissionsResultListener {
    private lateinit var context: Context
    private lateinit var channel: MethodChannel
    private var activity: Activity? = null
    private var activityBinding: ActivityPluginBinding? = null

    /** The "requestMicrophone" calls waiting for the system's answer. */
    private val asking = mutableListOf<MethodChannel.Result>()

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        NightCapture.attach(context)
        channel = MethodChannel(binding.binaryMessenger, "forge_night_capture")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        current?.takeIf { it.owner === this }?.let { stopListening(it.id) }
    }

    /** The id of the app's drawable named [name]; 0 when it has none. */
    @SuppressLint("DiscouragedApi") // The app names its icon, as forge_notifications takes it.
    private fun drawable(name: String): Int = context.resources.getIdentifier(name, "drawable", context.packageName)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "microphoneGranted" -> result.success(granted())
            "requestMicrophone" -> requestMicrophone(result)
            "start" -> {
                val folder = call.argument<String>("folder")
                    ?: return result.error("badArguments", "No folder", null)
                val notice = call.argument<Map<String, Any?>>("notification")
                    ?: return result.error("badArguments", "No notification", null)
                val iconName = notice["icon"] as? String ?: ""
                val icon = drawable(iconName)
                if (icon == 0) return result.error("badArguments", "No drawable $iconName", null)
                val notification = CaptureService.Notice(
                    notice["channel"] as? String ?: "",
                    notice["title"] as? String ?: "",
                    notice["text"] as? String,
                    icon,
                )
                NightCapture.start(folder, notification) { outcome ->
                    outcome.fold(result::success) { result.fail(it) }
                }
            }
            "stop" -> NightCapture.stop { result.success(null) }
            "setSoundsMuted" -> {
                val muted = call.argument<Boolean>("muted")
                    ?: return result.error("badArguments", "No muted", null)
                NightCapture.setSoundsMuted(muted)
                result.success(null)
            }
            "classify" -> {
                val logPath = call.argument<String>("logPath")
                    ?: return result.error("badArguments", "No logPath", null)
                try {
                    NightCapture.classify(logPath) { result.success(null) }
                } catch (error: CaptureException) {
                    result.fail(error)
                }
            }
            "status" -> result.success(NightCapture.status())
            "soundLabels" -> result.success(emptyList<String>())
            "setSoundModel" -> result.success(null)
            "listen" -> {
                val id = call.argument<String>("id")
                    ?: return result.error("badArguments", "No id", null)
                listen(id, result)
            }
            "cancel" -> {
                val id = call.argument<String>("id")
                    ?: return result.error("badArguments", "No id", null)
                stopListening(id)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun granted() =
        context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED

    /**
     * Whether `RECORD_AUDIO` is granted, after asking for it unless it
     * already is. The system shows its prompt until the user refuses it
     * for good (twice, or "Don't ask again"); after that it answers
     * denied at once. Denied and denied for good both answer false.
     * Without an activity it cannot ask ("noActivity"). Calls made while
     * the prompt shows get its answer too.
     */
    private fun requestMicrophone(result: MethodChannel.Result) {
        if (granted()) return result.success(true)
        val activity = activity
            ?: return result.error("noActivity", "No activity to ask from", null)
        asking += result
        if (asking.size == 1) {
            activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), ASK_MICROPHONE)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != ASK_MICROPHONE) return false
        // An empty answer is an ask cut short: read what stands.
        answerAsking(granted())
        return true
    }

    private fun answerAsking(granted: Boolean) {
        val waiting = asking.toList()
        asking.clear()
        waiting.forEach { it.success(granted) }
    }

    /**
     * Refused without the microphone, while another listening is on, or
     * without a started activity ("audioUnavailable"): the listening pauses
     * and resumes with that activity, so an engine without one, or an app
     * already in the background, would record unseen.
     */
    private fun listen(id: String, result: MethodChannel.Result) {
        if (!granted()) {
            return result.error("microphoneDenied", "The microphone is not granted", null)
        }
        if (!NightCapture.use.mayListen) {
            return result.error("alreadyRunning", "A night records, its sounds are written, or another listening is on", null)
        }
        val started = (activity as? LifecycleOwner)?.lifecycle?.currentState
            ?.isAtLeast(Lifecycle.State.STARTED) == true
        if (!started) {
            return result.error("audioUnavailable", "Not listening: no activity in the foreground", null)
        }
        val listener = LiveListener(context, emit = { level -> heard(id, level) }) { message ->
            if (current?.id == id) {
                current = null
                NightCapture.use.stopListening(id)
                channel.invokeMethod(
                    "listenEnded",
                    mapOf("id" to id, "code" to "audioUnavailable", "message" to message),
                )
            }
        }
        try {
            listener.start()
        } catch (error: Exception) {
            return result.error("audioUnavailable", "Not listening: ${error.message}", null)
        }
        current = Current(id, listener, this)
        NightCapture.use.listened(id)
        result.success(null)
    }

    private fun heard(id: String, level: Double) {
        channel.invokeMethod(
            "heard",
            mapOf("id" to id, "level" to level),
            object : MethodChannel.Result {
                override fun success(answer: Any?) {
                    if (answer != true) stopListening(id)
                }

                override fun error(code: String, message: String?, details: Any?) =
                    stopListening(id)

                override fun notImplemented() = stopListening(id)
            },
        )
    }

    /** Stops the listening [id]; another id, or none, changes nothing. */
    private fun stopListening(id: String) {
        val listening = current?.takeIf { it.id == id } ?: return
        current = null
        NightCapture.use.stopListening(id)
        listening.listener.stop()
    }

    private val lifecycle = object : Application.ActivityLifecycleCallbacks {
        override fun onActivityResumed(activity: Activity) {
            if (activity === this@ForgeNightCapturePlugin.activity) owned()?.foreground()
        }

        override fun onActivityStopped(activity: Activity) {
            if (activity === this@ForgeNightCapturePlugin.activity) owned()?.background()
        }

        override fun onActivityCreated(activity: Activity, state: Bundle?) {}
        override fun onActivityStarted(activity: Activity) {}
        override fun onActivityPaused(activity: Activity) {}
        override fun onActivitySaveInstanceState(activity: Activity, state: Bundle) {}
        override fun onActivityDestroyed(activity: Activity) {}
    }

    private fun owned() = current?.takeIf { it.owner === this }?.listener

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        activityBinding = binding
        binding.addRequestPermissionsResultListener(this)
        binding.activity.application.registerActivityLifecycleCallbacks(lifecycle)
    }

    override fun onDetachedFromActivity() {
        detach()
        // The prompt's answer would not reach this plugin: answer with what
        // stands now.
        answerAsking(granted())
    }

    private fun detach() {
        activityBinding?.removeRequestPermissionsResultListener(this)
        activityBinding = null
        activity?.application?.unregisterActivityLifecycleCallbacks(lifecycle)
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) =
        onAttachedToActivity(binding)

    /** A prompt showing is answered to the activity that comes back. */
    override fun onDetachedFromActivityForConfigChanges() = detach()

    /** The listening and the engine's plugin that started it. */
    private class Current(
        val id: String,
        val listener: LiveListener,
        val owner: ForgeNightCapturePlugin,
    )

    private fun MethodChannel.Result.fail(error: Throwable) {
        val capture = error as? CaptureException ?: CaptureException.audioUnavailable(error.message ?: "$error")
        error(capture.code, capture.message, null)
    }

    private companion object {
        const val ASK_MICROPHONE = 0x6D1C

        /** The process's one listening; changed only on the main thread. */
        var current: Current? = null
    }
}
