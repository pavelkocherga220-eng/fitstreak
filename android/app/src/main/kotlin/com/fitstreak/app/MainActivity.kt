package com.fitstreak.app

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private val billingBridge: StoreBillingBridge by lazy { StoreBillingBridge(this) }
    private val iconSkinBridge: IconSkinBridge by lazy { IconSkinBridge(this) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        billingBridge.handleIntent(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        billingBridge.register(flutterEngine.dartExecutor.binaryMessenger)
        iconSkinBridge.register(flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        billingBridge.handleIntent(intent)
    }
}
