package com.padelup.subflip

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // L'app donne à ses widgets ce qu'ils affichent (lib/widget_data.dart), à chaque changement.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "subflip/widget").setMethodCallHandler { call, result ->
            if (call.method == "save") {
                WidgetData.save(applicationContext, call.arguments as? String)
                SubflipWidget.refresh(applicationContext)
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
    }
}
