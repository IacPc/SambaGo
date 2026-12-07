package com.example.samba_go

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // This covers the Activity's engine. The transfer foreground service
        // runs a second engine and is registered separately, from
        // SambaGoApplication, because the platform can start that service
        // without this Activity ever existing.
        MediaStorePublisher.setUp(
            flutterEngine.dartExecutor.binaryMessenger,
            MediaStoreWriter(applicationContext),
        )
    }
}
