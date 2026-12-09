package dev.mobileappforge.forge_alarm

import android.Manifest
import android.app.Activity
import android.app.KeyguardManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.provider.Settings
import dev.mobileappforge.forge_alarm.core.AlarmLook
import dev.mobileappforge.forge_alarm.core.AlarmPhase
import dev.mobileappforge.forge_alarm.core.AlarmTone
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry

/**
 * Channels as on iOS: `forge_alarm` ("notifications",
 * "requestNotifications", "openSettings", "schedule" ({at, window, snooze,
 * snoozeLimit, snoozeUntil, title, snoozeLabel, stopLabel, channel, icon,
 * tone, ramp}), "ringNow", "snooze", "cancel", "status") and the event channel
 * `forge_alarm/status`, which sends the status at once and on every change.
 * Failures carry the codes of Dart's `AlarmError`.
 *
 * With an activity it also: stops the alarm when the notification's Stop
 * opens it ([InAppAlarm.STOP]); shows it over the lock screen, turning the
 * screen on, while the alarm rings; and when the ring ends other than by a
 * snooze, asks to unlock the phone, so Stop leads into the app.
 */
class ForgeAlarmPlugin :
    FlutterPlugin,
    ActivityAware,
    MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler,
    PluginRegistry.RequestPermissionsResultListener,
    PluginRegistry.NewIntentListener {
    private lateinit var context: Context
    private lateinit var flutterAssets: FlutterPlugin.FlutterAssets
    private lateinit var channel: MethodChannel
    private lateinit var events: EventChannel
    private var activityBinding: ActivityPluginBinding? = null
    private var sink: EventChannel.EventSink? = null

    /** Whether this plugin's activity shows over the lock screen. */
    private var overLockScreen = false

    /** The "requestNotifications" calls waiting for the system's answer. */
    private val asking = mutableListOf<MethodChannel.Result>()

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        flutterAssets = binding.flutterAssets
        InAppAlarm.start(context)
        channel = MethodChannel(binding.binaryMessenger, "forge_alarm")
        channel.setMethodCallHandler(this)
        events = EventChannel(binding.binaryMessenger, "forge_alarm/status")
        events.setStreamHandler(this)
        InAppAlarm.listen(this) {
            sink?.success(InAppAlarm.status)
            showOverLockScreen()
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        events.setStreamHandler(null)
        InAppAlarm.unlisten(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "notifications" -> result.success(notifications())
            "requestNotifications" -> requestNotifications(result)
            "openSettings" -> {
                context.startActivity(
                    Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
                result.success(null)
            }
            "schedule" -> schedule(call, result)
            "ringNow" -> run(result) { InAppAlarm.ringNow() }
            "snooze" -> run(result) { InAppAlarm.snooze() }
            "cancel" -> run(result) { InAppAlarm.cancel() }
            "status" -> result.success(InAppAlarm.status)
            else -> result.notImplemented()
        }
    }

    private fun schedule(call: MethodCall, result: MethodChannel.Result) {
        val at = call.argument<Number>("at")?.toLong()
        val snooze = call.argument<Number>("snooze")?.toLong()
        val title = call.argument<String>("title")
        val snoozeLabel = call.argument<String>("snoozeLabel")
        val stopLabel = call.argument<String>("stopLabel")
        val channelName = call.argument<String>("channel")
        val icon = call.argument<String>("icon")
        val tone = call.argument<String>("tone")
        val ramp = call.argument<Number>("ramp")?.toLong()
        if (at == null || snooze == null || title == null || snoozeLabel == null ||
            stopLabel == null || channelName == null || icon == null || tone == null || ramp == null
        ) {
            return result.error("badArguments", null, null)
        }
        run(result) {
            InAppAlarm.schedule(
                at = at,
                window = call.argument<Number>("window")?.toLong(),
                snooze = snooze,
                snoozeLimit = call.argument<Number>("snoozeLimit")?.toInt(),
                snoozeUntil = call.argument<Number>("snoozeUntil")?.toLong(),
                look = AlarmLook(title, snoozeLabel, stopLabel, channelName, icon),
                tone = AlarmTone(tone, ramp),
            ) { context.assets.open(flutterAssets.getAssetFilePathByName(tone)) }
        }
    }

    private fun run(result: MethodChannel.Result, work: () -> Unit) {
        try {
            work()
            result.success(null)
        } catch (failure: AlarmFailure) {
            result.error(failure.code, failure.message, null)
        }
    }

    // Notifications permission

    /**
     * Authorized while the app may post notifications; otherwise denied
     * once this package asked, or the user turned them off, and not
     * determined before.
     */
    private fun notifications(): String {
        if (context.getSystemService(NotificationManager::class.java).areNotificationsEnabled()) {
            return "authorized"
        }
        val granted = context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            android.content.pm.PackageManager.PERMISSION_GRANTED
        return if (granted || InAppAlarm.askedNotifications) "denied" else "notDetermined"
    }

    /**
     * Asks for `POST_NOTIFICATIONS` unless the app may already post; the
     * system shows its prompt until the user refuses it for good. Without
     * an activity it cannot ask ("failed"). Calls made while the prompt
     * shows get its answer too.
     */
    private fun requestNotifications(result: MethodChannel.Result) {
        if (notifications() == "authorized") return result.success("authorized")
        val activity = activityBinding?.activity
            ?: return result.error("failed", "No activity to ask from", null)
        asking += result
        if (asking.size == 1) {
            activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), ASK_NOTIFICATIONS)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != ASK_NOTIFICATIONS) return false
        // An empty answer is an ask cut short: it does not count as asked.
        if (grantResults.isNotEmpty()) InAppAlarm.askedNotifications = true
        answerAsking()
        return true
    }

    private fun answerAsking() {
        val waiting = asking.toList()
        asking.clear()
        val answer = notifications()
        waiting.forEach { it.success(answer) }
    }

    // Status stream

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
        this.sink = sink
        sink.success(InAppAlarm.status)
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    // The activity

    /** The notification's Stop opened the activity: the alarm stops. */
    override fun onNewIntent(intent: Intent): Boolean {
        if (intent.action != InAppAlarm.STOP) return false
        InAppAlarm.stop()
        return true
    }

    /**
     * While the alarm rings the activity shows over the lock screen and
     * turns the screen on. When the ring ends, except by a snooze, the
     * phone is asked to unlock, so the app is there after it; a snooze, or
     * an unlock that does not come, leaves the lock screen as it was.
     */
    private fun showOverLockScreen() {
        val activity = activityBinding?.activity ?: return
        val phase = InAppAlarm.record?.phase
        val ringing = phase == AlarmPhase.ALERTING
        if (ringing == overLockScreen) return
        overLockScreen = ringing
        activity.setTurnScreenOn(ringing)
        if (ringing) return activity.setShowWhenLocked(true)
        val keyguard = activity.getSystemService(KeyguardManager::class.java)
        if (phase == AlarmPhase.SNOOZED || !keyguard.isKeyguardLocked) {
            return activity.setShowWhenLocked(false)
        }
        keyguard.requestDismissKeyguard(
            activity,
            object : KeyguardManager.KeyguardDismissCallback() {
                override fun onDismissSucceeded() = leaveLockScreen(activity)

                override fun onDismissCancelled() = leaveLockScreen(activity)

                override fun onDismissError() = leaveLockScreen(activity)
            },
        )
    }

    private fun leaveLockScreen(activity: Activity) {
        if (!overLockScreen) activity.setShowWhenLocked(false)
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addRequestPermissionsResultListener(this)
        binding.addOnNewIntentListener(this)
        val intent = binding.activity.intent
        if (intent?.action == InAppAlarm.STOP) {
            // Handled once: a recreated activity gets the same intent.
            binding.activity.intent = Intent(intent).setAction(null)
            InAppAlarm.stop()
        }
        overLockScreen = false
        showOverLockScreen()
    }

    override fun onDetachedFromActivity() {
        detach()
        // The prompt's answer would not reach this plugin: answer with what
        // stands now.
        answerAsking()
    }

    private fun detach() {
        activityBinding?.removeRequestPermissionsResultListener(this)
        activityBinding?.removeOnNewIntentListener(this)
        activityBinding = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) =
        onAttachedToActivity(binding)

    /** A prompt showing is answered to the activity that comes back. */
    override fun onDetachedFromActivityForConfigChanges() = detach()

    private companion object {
        const val ASK_NOTIFICATIONS = 0x6A1A
    }
}
