package com.daytive.duetledger

import android.app.Activity
import android.app.AlertDialog
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.util.Base64
import android.webkit.CookieManager
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebView
import android.widget.Toast
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.FileProvider
import androidx.webkit.JavaScriptReplyProxy
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import org.json.JSONObject
import java.io.File
import java.io.OutputStream
import java.util.ArrayDeque
import java.util.concurrent.Executors

internal class AppFiles(
    private val activity: MainActivity,
    private val onSettings: () -> Unit,
) {
    private data class Export(val file: File, val name: String, val mime: String)
    private data class Transfer(val export: Export, val output: OutputStream)

    private val worker = Executors.newSingleThreadExecutor()
    private val cameraAuthority = "${activity.packageName}.camera"
    private val cameraDirectory = File(activity.cacheDir, "camera")
    private val exportDirectory = File(activity.cacheDir, "exports")
    private var pageGeneration = 0
    private var receiving = false
    private var chooser: ValueCallback<Array<Uri>>? = null
    private var pickerOpen = false
    private var choosingPhoto = false
    private var cameraFile: File? = null
    private var closed = false
    private var transfer: Transfer? = null // Accessed on the file worker.
    private val exports = ArrayDeque<Export>()
    private var saving: Export? = null

    private val pickFile = activity.registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
        pickerOpen = false
        val intent = result.data
        val files = if (result.resultCode != Activity.RESULT_OK || intent == null) {
            emptyList()
        } else {
            val clip = intent.clipData
            if (clip != null) List(clip.itemCount) { clip.getItemAt(it).uri } else listOfNotNull(intent.data)
        }
        val safeFiles = files.filter { it?.scheme == "content" && it.authority != cameraAuthority }.filterNotNull()
        if (choosingPhoto) {
            val selected = safeFiles.singleOrNull()
            if (selected == null) finishChoose(null) else preparePhoto(selected)
        } else finishChoose(safeFiles.toTypedArray().takeIf { it.isNotEmpty() })
    }

    private val camera = activity.registerForActivityResult(ActivityResultContracts.TakePicture()) { saved ->
        pickerOpen = false
        val file = cameraFile
        cameraFile = null
        if (saved && file != null && file.length() > 0 && chooser != null) {
            preparePhoto(FileProvider.getUriForFile(activity, cameraAuthority, file), file)
        } else {
            file?.delete()
            finishChoose(null)
        }
    }

    private val saveFile = activity.registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
        val export = saving ?: return@registerForActivityResult
        saving = null
        val target = result.data?.data?.takeIf { result.resultCode == Activity.RESULT_OK && it.scheme == "content" }
        worker.execute {
            val saved = target != null && runCatching {
                val destination = checkNotNull(activity.contentResolver.openOutputStream(target, "w"))
                destination.use { out -> export.file.inputStream().use { it.copyTo(out) } }
            }.isSuccess
            if (target != null && !saved) {
                runCatching { android.provider.DocumentsContract.deleteDocument(activity.contentResolver, target) }
            }
            export.file.delete()
            if (target != null) activity.runOnUiThread {
                if (!closed) notify(if (saved) R.string.file_saved else R.string.file_save_error)
            }
        }
        showNextSave()
    }

    init {
        worker.execute {
            val old = System.currentTimeMillis() - 86_400_000
            for (directory in listOf(cameraDirectory, exportDirectory)) {
                directory.listFiles()?.filter { it.lastModified() < old }?.forEach { it.delete() }
            }
        }
    }

    fun choose(callback: ValueCallback<Array<Uri>>, params: WebChromeClient.FileChooserParams) {
        if (pickerOpen) {
            callback.onReceiveValue(null)
            return
        }
        finishChoose(null)
        chooser = callback
        val types = params.acceptTypes.filter { it.contains('/') }
        val image = types.isNotEmpty() && types.all { it.startsWith("image/") }
        choosingPhoto = image && params.mode == WebChromeClient.FileChooserParams.MODE_OPEN
        if (choosingPhoto) {
            AlertDialog.Builder(activity)
                .setTitle(R.string.photo_title)
                .setItems(arrayOf(activity.getString(R.string.photo_camera), activity.getString(R.string.photo_choose))) { _, option ->
                    if (chooser !== callback) return@setItems
                    if (option == 0) takePhoto() else openPicker(types, multiple = false)
                }
                .setOnCancelListener { if (chooser === callback) finishChoose(null) }
                .show()
        } else {
            openPicker(types, params.mode == WebChromeClient.FileChooserParams.MODE_OPEN_MULTIPLE)
        }
    }

    private fun openPicker(types: List<String>, multiple: Boolean) {
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = types.singleOrNull() ?: "*/*"
            if (types.size > 1) putExtra(Intent.EXTRA_MIME_TYPES, types.toTypedArray())
            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, multiple)
        }
        try {
            pickFile.launch(intent)
            pickerOpen = true
        } catch (_: ActivityNotFoundException) {
            notify(R.string.file_unavailable)
            finishChoose(null)
        }
    }

    private fun takePhoto() {
        runCatching {
            cameraDirectory.mkdirs()
            val file = File.createTempFile("receipt-", ".jpg", cameraDirectory)
            cameraFile = file
            camera.launch(FileProvider.getUriForFile(activity, cameraAuthority, file))
            pickerOpen = true
        }.onFailure {
            cameraFile?.delete()
            cameraFile = null
            notify(R.string.file_unavailable)
            finishChoose(null)
        }
    }

    private fun preparePhoto(uri: Uri, capture: File? = null) {
        val pending = chooser ?: return
        pickerOpen = true
        worker.execute {
            val prepared = runCatching { ReceiptPhoto.prepare(activity.contentResolver, uri, cameraDirectory) }
            val converted = prepared.getOrNull()
            activity.runOnUiThread {
                pickerOpen = false
                if (closed || chooser !== pending) {
                    converted?.delete()
                    capture?.delete()
                    return@runOnUiThread
                }
                if (prepared.isFailure) {
                    capture?.delete()
                    notify(R.string.photo_error)
                    finishChoose(null)
                } else {
                    if (converted != null) capture?.delete()
                    val selected = converted?.let { FileProvider.getUriForFile(activity, cameraAuthority, it) } ?: uri
                    finishChoose(arrayOf(selected))
                }
            }
        }
    }

    private fun finishChoose(result: Array<Uri>?) {
        val callback = chooser
        chooser = null
        choosingPhoto = false
        callback?.onReceiveValue(result)
    }

    // The chosen server's main frame can offer files to the system save picker.
    fun attach(view: WebView, address: ServerAddress): Boolean {
        if (!WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER)) return false
        WebViewCompat.addWebMessageListener(view, "DuetLedgerFiles", setOf(address.origin)) { _, message, origin, mainFrame, reply ->
            if (mainFrame && !closed && address.permits(origin.toString()) && address.permits(view.url.orEmpty())) {
                message.data?.let { handleMessage(reply, it) }
            }
        }
        return true
    }

    private fun handleMessage(reply: JavaScriptReplyProxy, text: String) {
        if (text.length > 100_000) return
        val message = runCatching { JSONObject(text) }.getOrNull() ?: return
        val action = message.optString("action")
        if (action == "settings") {
            onSettings()
            return
        }
        val id = message.optInt("id", -1)
        if (id < 0 || receiving) return
        receiving = true
        val generation = pageGeneration
        worker.execute {
            val result = runCatching {
                when (action) {
                    "begin" -> beginExport(message)
                    "chunk" -> appendExport(message.getString("data"))
                    "end" -> finishExport()
                    "cancel" -> discardExport()
                    else -> error("Unknown export action")
                }
            }
            if (result.isFailure) discardExport()
            val exported = result.getOrNull() as? Export
            activity.runOnUiThread {
                if (closed || generation != pageGeneration) {
                    exported?.file?.delete()
                    return@runOnUiThread
                }
                receiving = false
                val response = JSONObject().put("id", id).put("ok", result.isSuccess)
                if (WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER)) {
                    runCatching { reply.postMessage(response.toString()) }
                }
                if (exported != null) {
                    exports.addLast(exported)
                    showNextSave()
                }
            }
        }
    }

    private fun beginExport(message: JSONObject) {
        check(transfer == null)
        val name = message.getString("name").replace(unsafeFileName, "_").trim().take(200)
        val mime = message.getString("mime").takeIf { mimeType.matches(it) } ?: "application/octet-stream"
        exportDirectory.mkdirs()
        val file = File.createTempFile("export-", ".tmp", exportDirectory)
        try {
            transfer = Transfer(Export(file, name.ifEmpty { "duet-ledger" }, mime), file.outputStream().buffered())
        } catch (error: Exception) {
            file.delete()
            throw error
        }
    }

    private fun appendExport(data: String) {
        require(data.length <= 90_000)
        checkNotNull(transfer).output.write(Base64.decode(data, Base64.NO_WRAP))
    }

    private fun finishExport(): Export {
        val current = checkNotNull(transfer)
        current.output.close()
        transfer = null
        return current.export
    }

    private fun discardExport() {
        val current = transfer ?: return
        transfer = null
        runCatching { current.output.close() }
        current.export.file.delete()
    }

    private fun showNextSave() {
        while (saving == null && exports.isNotEmpty()) {
            val export = exports.removeFirst()
            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = export.mime
                putExtra(Intent.EXTRA_TITLE, export.name)
            }
            try {
                saving = export
                saveFile.launch(intent)
            } catch (_: ActivityNotFoundException) {
                saving = null
                export.file.delete()
                notify(R.string.file_save_error)
            }
        }
    }

    fun disconnectPage() {
        finishChoose(null)
        pageGeneration++
        receiving = false
        worker.execute(::discardExport)
    }

    fun flushCookies() {
        worker.execute { CookieManager.getInstance().flush() }
    }

    fun close() {
        closed = true
        disconnectPage()
        for (export in exports) export.file.delete()
        saving?.file?.delete()
        worker.shutdown()
    }

    private fun notify(message: Int) =
        Toast.makeText(activity, message, Toast.LENGTH_SHORT).show()

    companion object {
        private val unsafeFileName = Regex("""[\\/\p{Cntrl}]""")
        private val mimeType = Regex("""[\w.+-]+/[\w.+-]+""")
    }
}
