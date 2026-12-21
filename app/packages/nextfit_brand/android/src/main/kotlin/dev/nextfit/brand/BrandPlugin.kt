package dev.nextfit.brand

import android.content.Context
import android.content.Intent
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import org.json.JSONException

class BrandPlugin : FlutterPlugin, ActivityAware, MethodChannel.MethodCallHandler, PluginRegistry.NewIntentListener {
    private lateinit var context: Context
    private lateinit var channel: MethodChannel
    private var screen: ActivityPluginBinding? = null

    override fun onAttachedToEngine(b: FlutterPlugin.FlutterPluginBinding) {
        context = b.applicationContext
        Screen.watch(context)
        channel = MethodChannel(b.binaryMessenger, "nextfit/icon").also { it.setMethodCallHandler(this) }
    }

    override fun onDetachedFromEngine(b: FlutterPlugin.FlutterPluginBinding) = channel.setMethodCallHandler(null)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "show") return result.notImplemented()
        try {
            Brand.save(context, call.arguments as String)
            result.success(null)
        } catch (e: JSONException) {
            result.error("days", "The days could not be read.", null)
        }
    }

    override fun onNewIntent(intent: Intent): Boolean {
        if (intent.action != DayWidget.HOME) return false
        channel.invokeMethod("home", null)
        return true
    }

    override fun onAttachedToActivity(b: ActivityPluginBinding) {
        screen = b
        b.addOnNewIntentListener(this)
    }

    override fun onDetachedFromActivity() {
        screen?.removeOnNewIntentListener(this)
        screen = null
    }

    override fun onReattachedToActivityForConfigChanges(b: ActivityPluginBinding) = onAttachedToActivity(b)
    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()
}
