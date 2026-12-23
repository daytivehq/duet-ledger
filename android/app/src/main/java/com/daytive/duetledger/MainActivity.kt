package com.daytive.duetledger

import java.net.HttpURLConnection
import java.net.URL
import org.json.JSONObject
import android.app.AlertDialog
import android.content.Intent
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.content.res.ColorStateList
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.Icon
import android.graphics.drawable.RippleDrawable
import android.net.Uri
import android.net.http.SslError
import android.os.Bundle
import android.text.InputType
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.webkit.CookieManager
import android.webkit.RenderProcessGoneDetail
import android.webkit.SslErrorHandler
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Button
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.OnBackPressedCallback
import androidx.activity.enableEdgeToEdge
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat

class MainActivity : ComponentActivity() {
    private lateinit var root: FrameLayout
    private lateinit var progress: ProgressBar
    private lateinit var files: AppFiles
    private var panel: ScrollView? = null
    private var web: WebView? = null
    private var server: ServerAddress? = null
    private var failed = false
    private var settingsOpen = false
    private val preferences by lazy { getSharedPreferences("connection", MODE_PRIVATE) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        files = AppFiles(this, ::showConnection)
        enableEdgeToEdge()
        root = FrameLayout(this).apply { setBackgroundColor(getColor(R.color.surface)) }
        ViewCompat.setOnApplyWindowInsetsListener(root) { view, insets ->
            val safe = insets.getInsets(
                WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout()
            )
            val keyboard = insets.getInsets(WindowInsetsCompat.Type.ime())
            view.setPadding(safe.left, safe.top, safe.right, maxOf(safe.bottom, keyboard.bottom))
            WindowInsetsCompat.CONSUMED
        }
        progress = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal).apply {
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
            progressTintList = ColorStateList.valueOf(getColor(R.color.accent))
            visibility = View.GONE
        }
        root.addView(progress, FrameLayout.LayoutParams(-1, dp(3), Gravity.TOP))
        setContentView(root)

        server = ServerAddress.parse(preferences.getString("server", "").orEmpty(), BuildConfig.DEBUG)
        val configured = server
        if (configured == null) {
            showConnection()
        } else {
            openServer(configured, savedInstanceState?.getBundle("web"))
            if (intent.action == SETTINGS || savedInstanceState?.getBoolean("settings") == true) {
                showConnection()
            }
        }

        onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() {
                val view = web
                when {
                    settingsOpen && server != null -> closeConnection()
                    !failed && view != null && view.canGoBack() -> view.goBack()
                    // Keep the page alive when Back is pressed during receipt analysis.
                    !failed && view != null -> moveTaskToBack(true)
                    else -> finish()
                }
            }
        })

        val shortcutIntent = Intent(this, MainActivity::class.java).setAction(SETTINGS)
        val shortcut = ShortcutInfo.Builder(this, "connection")
            .setShortLabel(getString(R.string.connection_settings))
            .setIcon(Icon.createWithResource(this, R.drawable.duet_icon))
            .setIntent(shortcutIntent)
            .build()
        Thread {
            val shortcuts = getSystemService(ShortcutManager::class.java)
            shortcuts.dynamicShortcuts = listOf(shortcut)
            if (intent.action == SETTINGS) shortcuts.reportShortcutUsed(shortcut.id)
        }.start()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action == SETTINGS) {
            showConnection()
            getSystemService(ShortcutManager::class.java).reportShortcutUsed("connection")
        }
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        web?.let { view -> outState.putBundle("web", Bundle().also { view.saveState(it) }) }
        outState.putBoolean("settings", settingsOpen)
    }

    override fun onPause() {
        super.onPause()
        web?.let {
            it.onPause()
            files.flushCookies()
        }
    }

    override fun onResume() {
        super.onResume()
        web?.onResume()
    }

    override fun onDestroy() {
        destroyWeb()
        files.close()
        super.onDestroy()
    }

    @Suppress("SetJavaScriptEnabled")
    private fun openServer(address: ServerAddress, savedWeb: Bundle? = null) {
        destroyWeb()
        clearPanel()
        failed = false
        val view = runCatching { WebView(this) }.getOrElse {
            showError(R.string.connection_error_help)
            return
        }
        web = view
        view.setBackgroundColor(getColor(R.color.surface))
        with(view.settings) {
            javaScriptEnabled = true
            domStorageEnabled = true
            allowFileAccess = false
            allowContentAccess = false
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            setSupportMultipleWindows(false)
            javaScriptCanOpenWindowsAutomatically = false
            userAgentString += " DuetLedgerAndroid/${BuildConfig.VERSION_NAME}"
        }
        CookieManager.getInstance().setAcceptThirdPartyCookies(view, false)
        if (BuildConfig.DEBUG) WebView.setWebContentsDebuggingEnabled(true)
        val supportsFileBridge = files.attach(view, address)
        view.webViewClient = browserClient(address)
        view.webChromeClient = object : WebChromeClient() {
            override fun onProgressChanged(view: WebView, newProgress: Int) {
                if (web !== view) return
                progress.progress = newProgress
                updateVisibility()
            }

            override fun onShowFileChooser(
                webView: WebView,
                callback: ValueCallback<Array<Uri>>,
                params: FileChooserParams,
            ): Boolean {
                if (webView !== web || !address.permits(webView.url.orEmpty())) {
                    callback.onReceiveValue(null)
                    return true
                }
                files.choose(callback, params)
                return true
            }
        }
        // Older web builds use download links that Android's WebView cannot save.
        view.setDownloadListener { _, _, _, _, _ ->
            val message = if (supportsFileBridge) R.string.download_update else R.string.webview_update
            Toast.makeText(this, message, Toast.LENGTH_LONG).show()
        }
        root.addView(view, 0, FrameLayout.LayoutParams(-1, -1))
        progress.progress = 0
        updateVisibility()
        if (savedWeb == null || view.restoreState(savedWeb) == null) {
            view.loadUrl(address.origin + "/")
        }
    }

    private fun browserClient(address: ServerAddress) = object : WebViewClient() {
        override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
            val url = request.url
            if (address.permits(url.toString())) return false
            if (!request.isForMainFrame) return true
            if (request.hasGesture() && url.scheme in setOf("https", "http", "mailto")) {
                try {
                    startActivity(Intent(Intent.ACTION_VIEW, url).addCategory(Intent.CATEGORY_BROWSABLE))
                } catch (_: android.content.ActivityNotFoundException) {
                    Toast.makeText(this@MainActivity, R.string.external_unavailable, Toast.LENGTH_SHORT).show()
                }
            } else if (!request.hasGesture()) {
                showError(R.string.connection_error_help)
            }
            return true
        }

        override fun onPageStarted(view: WebView, url: String, favicon: android.graphics.Bitmap?) {
            if (view !== web) return
            files.disconnectPage()
            if (!address.permits(url)) {
                view.stopLoading()
                showError(R.string.connection_error_help)
            }
        }

        override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
            if (view === web && request.isForMainFrame) showError(R.string.connection_error_help)
        }

        override fun onReceivedHttpError(view: WebView, request: WebResourceRequest, error: WebResourceResponse) {
            if (view === web && request.isForMainFrame) showError(R.string.connection_error_help)
        }

        override fun onReceivedSslError(view: WebView, handler: SslErrorHandler, error: SslError) {
            handler.cancel()
            if (view === web && error.url == view.url) showError(R.string.privacy_error)
        }

        override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
            if (view === web) {
                destroyWeb()
                showError(R.string.connection_error_help)
            }
            return true
        }
    }

    private fun destroyWeb() {
        files.disconnectPage()
        web?.let { view ->
            web = null
            root.removeView(view)
            view.stopLoading()
            view.destroy()
        }
    }

    private fun serverVersion(address: ServerAddress): String? = runCatching {
        val connection = URL(address.origin + "/api/status").openConnection() as HttpURLConnection
        try {
            connection.connectTimeout = 4000
            connection.readTimeout = 4000
            connection.instanceFollowRedirects = false
            connection.useCaches = false
            if (connection.responseCode != 200) return null
            val body = connection.inputStream.bufferedReader().use { reader ->
                buildString {
                    while (length < 4096) {
                        val ch = reader.read()
                        if (ch < 0) break
                        append(ch.toChar())
                    }
                }
            }
            JSONObject(body).getString("version").takeIf {
                it.matches(Regex("[0-9]+[.][0-9]+[.][0-9]+[a-zA-Z0-9.+_-]*"))
            }
        } finally {
            connection.disconnect()
        }
    }.getOrNull()

    private fun showConnection() {
        settingsOpen = true
        val column = createPanel(R.string.connect_title, R.string.connect_message)
        val field = EditText(this).apply {
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_URI
            imeOptions = EditorInfo.IME_ACTION_GO
            isSingleLine = true
            hint = getString(R.string.server_example)
            contentDescription = getString(R.string.server_address)
            setText(server?.origin.orEmpty())
            setSelectAllOnFocus(true)
        }
        column.addView(field, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(16) })
        column.addView(TextView(this).apply {
            text = getString(R.string.app_version, BuildConfig.VERSION_NAME)
            setTextColor(getColor(R.color.muted))
            textSize = 13f
        }, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(12) })
        val versionLabel = TextView(this).apply {
            setTextColor(getColor(R.color.muted))
            textSize = 13f
            text = getString(R.string.server_version, getString(
                if (server == null) R.string.no_server else R.string.checking_version
            ))
        }
        column.addView(versionLabel)
        server?.let { configured ->
            Thread {
                val version = serverVersion(configured)
                runOnUiThread {
                    if (versionLabel.isAttachedToWindow && server == configured) {
                        versionLabel.text = getString(R.string.server_version,
                            version ?: getString(R.string.version_unavailable))
                    }
                }
            }.start()
        }
        fun connect() {
            val address = ServerAddress.parse(field.text.toString(), BuildConfig.DEBUG)
            if (address == null) {
                field.error = getString(R.string.invalid_address)
                return
            }
            if (server == address && !failed && web != null) {
                closeConnection()
                return
            }
            val save = {
                val previous = server
                getSystemService(InputMethodManager::class.java).hideSoftInputFromWindow(field.windowToken, 0)
                settingsOpen = false
                server = address
                preferences.edit().putString("server", address.origin).apply()
                if (previous == address && web != null) retryConnection() else openServer(address)
            }
            if (server != null && server != address) {
                AlertDialog.Builder(this)
                    .setTitle(R.string.switch_server)
                    .setMessage(R.string.switch_server_help)
                    .setNegativeButton(R.string.cancel, null)
                    .setPositiveButton(R.string.connect) { _, _ -> save() }
                    .show()
            } else {
                save()
            }
        }
        field.setOnEditorActionListener { _, action, _ ->
            if (action != EditorInfo.IME_ACTION_GO) return@setOnEditorActionListener false
            connect()
            true
        }
        addButton(column, R.string.connect, primary = true, action = ::connect)
        if (server != null) addButton(column, R.string.cancel, action = ::closeConnection)
    }

    private fun closeConnection() {
        settingsOpen = false
        if (failed) showError(R.string.connection_error_help) else clearPanel()
    }

    private fun showError(message: Int) {
        failed = true
        files.disconnectPage()
        if (settingsOpen) return
        val column = createPanel(R.string.connection_error, message)
        addButton(column, R.string.retry, primary = true, action = ::retryConnection)
        addButton(column, R.string.connection_settings, action = ::showConnection)
    }

    private fun retryConnection() {
        val address = server ?: return showConnection()
        val view = web
        if (view == null) {
            openServer(address)
        } else {
            failed = false
            progress.progress = 0
            clearPanel()
            if (address.permits(view.url.orEmpty())) view.reload() else view.loadUrl(address.origin + "/")
        }
    }

    private fun createPanel(title: Int, message: Int): LinearLayout {
        panel?.let(root::removeView)
        val screen = ScrollView(this).apply { isFillViewport = true }
        val frame = FrameLayout(this)
        val content = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(28), dp(32), dp(28), dp(32))
            isFocusableInTouchMode = true
        }
        frame.addView(content, FrameLayout.LayoutParams(-1, -2, Gravity.CENTER))
        frame.addOnLayoutChangeListener { _, left, _, right, _, _, _, _, _ ->
            val width = minOf(right - left, dp(460))
            if (width > 0 && content.layoutParams.width != width) {
                content.layoutParams = FrameLayout.LayoutParams(width, -2, Gravity.CENTER)
            }
        }
        screen.addView(frame, ViewGroup.LayoutParams(-1, -1))
        root.addView(screen, FrameLayout.LayoutParams(-1, -1))
        panel = screen
        updateVisibility()
        content.addView(ImageView(this).apply { setImageResource(R.drawable.duet_icon) },
            LinearLayout.LayoutParams(dp(56), dp(56)))
        content.addView(TextView(this).apply {
            setText(title)
            setTextColor(getColor(R.color.on_surface))
            textSize = 26f
            setTypeface(typeface, Typeface.BOLD)
        }, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(20) })
        content.addView(TextView(this).apply {
            setText(message)
            setTextColor(getColor(R.color.muted))
            textSize = 15f
        }, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(8) })
        content.requestFocus()
        return content
    }

    private fun addButton(column: LinearLayout, title: Int, primary: Boolean = false, action: () -> Unit) {
        column.addView(Button(this).apply {
            setText(title)
            isAllCaps = false
            minHeight = dp(48)
            setTextColor(getColor(if (primary) R.color.on_accent else R.color.accent))
            val shape = GradientDrawable().apply {
                cornerRadius = dp(12).toFloat()
                if (primary) setColor(getColor(R.color.accent)) else setStroke(dp(1), getColor(R.color.accent))
            }
            background = RippleDrawable(ColorStateList.valueOf(0x220E3C25), shape, null)
            setOnClickListener { action() }
        }, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(12) })
    }

    private fun clearPanel() {
        panel?.let(root::removeView)
        panel = null
        updateVisibility()
    }

    private fun updateVisibility() {
        web?.visibility = if (panel == null) View.VISIBLE else View.INVISIBLE
        progress.visibility = if (web != null && panel == null && progress.progress < 100) View.VISIBLE else View.GONE
    }

    private fun dp(value: Int) = (value * resources.displayMetrics.density + 0.5f).toInt()

    companion object {
        private const val SETTINGS = "com.daytive.duetledger.CONNECTION_SETTINGS"
    }
}
