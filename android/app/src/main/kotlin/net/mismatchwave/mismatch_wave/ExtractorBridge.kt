package net.mismatchwave.mismatch_wave

import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

// Register from MainActivity.configureFlutterEngine: ExtractorBridge(flutterEngine.dartExecutor.binaryMessenger)
class ExtractorBridge(messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    init {
        ExtractorCore.init(OkHttpDownloader())
        MethodChannel(messenger, "mismatch_wave/extractor").setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        scope.launch { // result.* must be called on the main thread
            try {
                val service = call.argument<String>("service")!!
                val value: Any? = withContext(Dispatchers.IO) {
                    when (call.method) {
                        "search" -> ExtractorCore.search(service, call.argument<String>("query")!!)
                        "trending" -> ExtractorCore.trending(service)
                        "related" -> ExtractorCore.related(service, call.argument<String>("url")!!)
                        "streams" -> ExtractorCore.streams(service, call.argument<String>("url")!!)
                        else -> Unit
                    }
                }
                if (value == Unit) result.notImplemented() else result.success(value)
            } catch (e: Exception) {
                result.error(ExtractorCore.errorCode(e), e.message ?: e.toString(), e.stackTraceToString())
            }
        }
    }
}
