package sk.greenybeany.betteruis

import android.app.DownloadManager
import android.net.Uri
import android.os.Environment
import android.webkit.MimeTypeMap
import android.webkit.URLUtil
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// Downloads from UIS (home_page.dart, onDownloadStartRequest) go to the
/// system download manager with the WebView's cookies: the file lands in
/// Downloads and the "done" notification opens it.
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "betteruis/download")
            .setMethodCallHandler { call, result ->
                if (call.method != "enqueue") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    val url = call.argument<String>("url")!!
                    var mime = call.argument<String>("mimeType").orEmpty()
                    val name = call.argument<String>("name").orEmpty()
                        .ifEmpty { URLUtil.guessFileName(url, call.argument<String>("disposition"), mime.ifEmpty { null }) }
                        .replace(Regex("[\\/:*?\"<>|]"), "_")
                    if (mime.isEmpty() || mime == "application/octet-stream") {
                        mime = MimeTypeMap.getSingleton()
                            .getMimeTypeFromExtension(name.substringAfterLast('.', "").lowercase()) ?: mime
                    }
                    val req = DownloadManager.Request(Uri.parse(url))
                        .setTitle(name)
                        .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
                        .setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, name)
                    call.argument<String>("cookie")?.takeIf { it.isNotEmpty() }?.let { req.addRequestHeader("Cookie", it) }
                    call.argument<String>("userAgent")?.takeIf { it.isNotEmpty() }?.let { req.addRequestHeader("User-Agent", it) }
                    if (mime.isNotEmpty()) req.setMimeType(mime)
                    (getSystemService(DOWNLOAD_SERVICE) as DownloadManager).enqueue(req)
                    result.success(name)
                } catch (e: Exception) {
                    result.error("download", e.message, null)
                }
            }
    }
}
