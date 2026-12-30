package com.nearby.pilot.nearby

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.view.WindowManager
import android.os.Bundle

class MainActivity : FlutterActivity() {
    private var priorSecure = true
    private var viewingStory = false
    private var activeToken: String? = null
    private var foreground = true
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Private app surfaces stay protected; only a verified friend/owner Story relaxes it.
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nearby/capture")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "enter" -> {
                        if (!viewingStory) priorSecure = window.attributes.flags and WindowManager.LayoutParams.FLAG_SECURE != 0
                        activeToken = call.argument<String>("id")
                        viewingStory = true
                        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        result.success(true)
                    }
                    "protect" -> {
                        if (activeToken == call.argument<String>("id")) {
                            if (call.argument<Boolean>("value") == true || !foreground) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            else if (viewingStory) window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                        result.success(null)
                    }
                    "exit" -> {
                        if (viewingStory && activeToken == call.argument<String>("id")) {
                            if (priorSecure || !foreground) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            viewingStory = false
                            activeToken = null
                        }
                        result.success(null)
                    }
                    "status" -> {
                        if (applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE != 0)
                            result.success(window.attributes.flags and WindowManager.LayoutParams.FLAG_SECURE != 0)
                        else result.notImplemented()
                    }
                    else -> result.notImplemented()
                }
            }
    }
    override fun onPause() {
        foreground = false
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        super.onPause()
    }
    override fun onResume() {
        super.onResume()
        foreground = true
        // Story protection is relaxed only by a fresh verified Flutter decision.
        if (!viewingStory) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }
}
