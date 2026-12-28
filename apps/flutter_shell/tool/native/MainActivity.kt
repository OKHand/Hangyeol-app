package com.hangyeolseed.hangyeol_platform

import android.content.Context
import android.net.Uri
import android.print.PrintAttributes
import android.print.PrintManager
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.browser.customtabs.CustomTabsClient
import androidx.browser.customtabs.CustomTabsIntent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    // Keep a reference until the print job starts so Android WebView isn't GC'd mid-render.
    private var activePrintWebView: WebView? = null

    private fun loginUri(value: String): Uri? {
        if (value.length > 8192) return null
        val uri = Uri.parse(value)
        if (uri.scheme != "https" || uri.host != "accounts.google.com" ||
            uri.path != "/AccountChooser" || uri.port !in listOf(-1, 443) ||
            !uri.userInfo.isNullOrEmpty() || !uri.fragment.isNullOrEmpty() ||
            uri.queryParameterNames != setOf("continue", "service", "hl") ||
            uri.getQueryParameters("continue").size != 1 ||
            uri.getQueryParameters("service") != listOf("wise") ||
            uri.getQueryParameters("hl") != listOf("ko")) return null
        val target = Uri.parse(uri.getQueryParameter("continue") ?: return null)
        if (target.scheme != "https" || target.host != "script.google.com" ||
            target.port !in listOf(-1, 443) || !target.userInfo.isNullOrEmpty() ||
            !target.fragment.isNullOrEmpty() ||
            !Regex("^/macros/s/[A-Za-z0-9_-]+/exec$").matches(target.path ?: "") ||
            target.queryParameterNames != setOf("device") ||
            target.getQueryParameters("device").size != 1 ||
            !Regex("^[a-f0-9]{64}$").matches(target.getQueryParameter("device") ?: "")) return null
        return uri
    }

    private fun printHtmlDocument(title: String, html: String, landscape: Boolean, result: MethodChannel.Result) {
        if (html.isBlank() || html.length > 4_000_000) {
            result.error("INVALID_PRINT", "인쇄할 문서가 너무 크거나 비어 있습니다.", null)
            return
        }
        runOnUiThread {
            try {
                val webView = WebView(this)
                webView.settings.apply {
                    javaScriptEnabled = false
                    allowFileAccess = false
                    allowContentAccess = false
                    domStorageEnabled = false
                }
                activePrintWebView = webView
                var finished = false
                webView.webViewClient = object : WebViewClient() {
                    override fun shouldOverrideUrlLoading(view: WebView?, request: WebResourceRequest?): Boolean = true
                    override fun onPageFinished(view: WebView, url: String?) {
                        if (finished) return
                        finished = true
                        try {
                            val printManager = getSystemService(Context.PRINT_SERVICE) as PrintManager
                            val jobName = title.ifBlank { "한결씨드 작황현황" }
                            val adapter = view.createPrintDocumentAdapter(jobName)
                            val attrs = PrintAttributes.Builder()
                                .setMediaSize(if (landscape) PrintAttributes.MediaSize.ISO_A4.asLandscape() else PrintAttributes.MediaSize.ISO_A4)
                                .setColorMode(PrintAttributes.COLOR_MODE_COLOR)
                                .build()
                            printManager.print(jobName, adapter, attrs)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("PRINT_FAILED", e.message ?: "인쇄 창을 열지 못했습니다.", null)
                        }
                    }
                }
                webView.loadDataWithBaseURL(null, html, "text/html", "UTF-8", null)
            } catch (e: Exception) {
                result.error("PRINT_FAILED", e.message ?: "인쇄를 준비하지 못했습니다.", null)
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hangyeol/isolated_auth_browser")
            .setMethodCallHandler { call, result ->
                if (call.method != "open") { result.notImplemented(); return@setMethodCallHandler }
                try {
                    val uri = loginUri(call.arguments as? String ?: "")
                    if (uri == null) {
                        result.error("INVALID_URL", "Invalid Google login URL", null)
                        return@setMethodCallHandler
                    }
                    // Only use providers that advertise official ephemeral tabs.
                    val browser = listOf("com.android.chrome", "com.chrome.beta", "com.chrome.dev", "com.chrome.canary")
                        .firstOrNull { CustomTabsClient.isEphemeralBrowsingSupported(this, it) }
                    if (browser == null) { result.success(false); return@setMethodCallHandler }
                    val tab = CustomTabsIntent.Builder().setEphemeralBrowsingEnabled(true).setShowTitle(true).build()
                    tab.intent.setPackage(browser)
                    tab.launchUrl(this, uri)
                    result.success(true)
                } catch (_: Exception) { result.success(false) }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hangyeol/print")
            .setMethodCallHandler { call, result ->
                if (call.method != "printHtml") { result.notImplemented(); return@setMethodCallHandler }
                val args = call.arguments as? Map<*, *>
                val title = args?.get("title") as? String ?: "한결씨드 작황현황"
                val html = args?.get("html") as? String ?: ""
                val landscape = args?.get("landscape") as? Boolean ?: true
                printHtmlDocument(title, html, landscape, result)
            }
    }
}
