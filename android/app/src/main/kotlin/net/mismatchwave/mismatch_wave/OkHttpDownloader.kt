package net.mismatchwave.mismatch_wave

import okhttp3.OkHttpClient
import okhttp3.RequestBody.Companion.toRequestBody
import org.schabi.newpipe.extractor.downloader.Downloader
import org.schabi.newpipe.extractor.downloader.Request
import org.schabi.newpipe.extractor.downloader.Response
import org.schabi.newpipe.extractor.exceptions.ReCaptchaException
import java.io.IOException
import java.util.concurrent.TimeUnit

// Modeled on NewPipe's DownloaderImpl (dev branch). Cookies/YouTube restricted mode dropped: only SC + BC are used.
class OkHttpDownloader(
    val client: OkHttpClient = OkHttpClient.Builder().readTimeout(30, TimeUnit.SECONDS).build(),
    private val retries: Int = 1,
) : Downloader() {
    override fun execute(request: Request): Response {
        val body = request.dataToSend()?.toRequestBody()
        val builder = okhttp3.Request.Builder()
            .method(request.httpMethod(), body)
            .url(request.url())
            .addHeader("User-Agent", USER_AGENT)
        request.headers().forEach { (name, values) ->
            builder.removeHeader(name)
            values.forEach { builder.addHeader(name, it) }
        }
        call(builder.build()).use { resp ->
            if (resp.code == 429) throw ReCaptchaException("reCaptcha Challenge requested", request.url())
            return Response(resp.code, resp.message, resp.headers.toMultimap(), resp.body.string(), resp.request.url.toString())
        }
    }

    // Retry idempotent requests: SoundCloud's CloudFront hosts intermittently fail to connect, and
    // SoundcloudParsingHelper.clientId() gives up on the first IOException.
    private fun call(req: okhttp3.Request): okhttp3.Response {
        repeat(retries) {
            try {
                return client.newCall(req).execute()
            } catch (e: IOException) {
                if (req.method != "GET" && req.method != "HEAD") throw e
            }
        }
        return client.newCall(req).execute()
    }

    companion object {
        const val USER_AGENT = "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) Gecko/20100101 Firefox/140.0"
    }
}
