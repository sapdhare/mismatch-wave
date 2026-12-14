package net.mismatchwave.mismatch_wave

import android.content.Intent
import android.os.Bundle
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// AudioServiceActivity: audio_service shares one engine between the activity and the playback service.
class MainActivity : AudioServiceActivity() {
    private var share: MethodChannel? = null
    private var pendingShare: String? = null // text shared before Flutter asked for it

    override fun onCreate(savedInstanceState: Bundle?) {
        pendingShare = sharedText(intent)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        ExtractorBridge(messenger)
        MediaBridge(applicationContext, messenger)
        // "Share -> MisMatch Wave" from another app: Flutter asks for text shared at launch, later shares are pushed.
        share = MethodChannel(messenger, "mismatch_wave/share").apply {
            setMethodCallHandler { call, result ->
                if (call.method == "initial") {
                    result.success(pendingShare)
                    pendingShare = null
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val text = sharedText(intent) ?: return
        share?.invokeMethod("shared", text) ?: run { pendingShare = text }
    }

    private fun sharedText(i: Intent?): String? =
        if (i?.action == Intent.ACTION_SEND && i.type == "text/plain") i.getStringExtra(Intent.EXTRA_TEXT) else null
}
