package net.mismatchwave.mismatch_wave

import android.content.Context
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.net.Uri
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.jaudiotagger.audio.AudioFileIO
import org.jaudiotagger.tag.FieldKey
import org.jaudiotagger.tag.TagOptionSingleton
import org.jaudiotagger.tag.images.ArtworkFactory
import java.io.File
import java.nio.ByteBuffer

// Post-processing for downloaded songs: remux (DASH/fMP4 -> plain m4a), write tags + cover, delete from MediaStore.
class MediaBridge(private val context: Context, messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    init {
        TagOptionSingleton.getInstance().isAndroid = true // ArtworkFactory without ImageIO
        MethodChannel(messenger, "mismatch_wave/media").setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        scope.launch {
            try {
                val value: Any? = withContext(Dispatchers.IO) {
                    when (call.method) {
                        "remuxToM4a" -> { remuxToM4a(call.argument("src")!!, call.argument("dst")!!); true }
                        "tag" -> {
                            tag(call.argument("path")!!, call.argument("title")!!, call.argument("artist")!!, call.argument<ByteArray>("cover"))
                            true
                        }
                        "deleteMedia" -> context.contentResolver.delete(Uri.parse(call.argument<String>("uri")!!), null, null) > 0
                        else -> Unit
                    }
                }
                if (value == Unit) result.notImplemented() else result.success(value)
            } catch (e: Exception) {
                result.error("media_error", e.message ?: e.toString(), null)
            }
        }
    }

    private fun remuxToM4a(src: String, dst: String) {
        val ex = MediaExtractor().apply { setDataSource(src) }
        val track = (0 until ex.trackCount).first { ex.getTrackFormat(it).getString(MediaFormat.KEY_MIME)!!.startsWith("audio/") }
        ex.selectTrack(track)
        val fmt = ex.getTrackFormat(track)
        val mux = MediaMuxer(dst, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        try {
            val out = mux.addTrack(fmt)
            mux.start()
            val size = if (fmt.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) fmt.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE) else 1 shl 20
            val buf = ByteBuffer.allocate(size)
            val info = MediaCodec.BufferInfo()
            while (true) {
                val n = ex.readSampleData(buf, 0)
                if (n < 0) break
                info.set(0, n, ex.sampleTime, MediaCodec.BUFFER_FLAG_KEY_FRAME)
                mux.writeSampleData(out, buf, info)
                ex.advance()
            }
            mux.stop()
        } finally {
            mux.release()
            ex.release()
        }
    }

    private fun tag(path: String, title: String, artist: String, cover: ByteArray?) {
        val f = AudioFileIO.read(File(path))
        val t = f.tagOrCreateAndSetDefault
        t.setField(FieldKey.TITLE, title)
        t.setField(FieldKey.ARTIST, artist)
        if (cover != null) {
            val art = ArtworkFactory.getNew().apply { binaryData = cover; mimeType = "image/jpeg"; description = ""; pictureType = 3 }
            t.deleteArtworkField()
            t.setField(art)
        }
        f.commit()
    }
}
