package ink.pengfei.lvguo_mobile

import android.app.Activity
import android.app.PictureInPictureParams
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.AudioManager
import android.media.MediaMetadata
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import android.util.Base64
import android.util.Rational
import android.view.KeyEvent
import android.widget.Toast
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.math.max

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "lvguo_mobile/native"
        private const val UPDATE_EVENT_CHANNEL = "lvguo_mobile/update_events"
        private const val HONGGUO_PKG = "com.phoenix.read"
        private const val REQ_PICK_IMAGE = 10901
        private const val PREFS_UPDATE = "lvguo_update_prefs"
        private const val KEY_PENDING_APK = "pending_apk_path"
        private const val KEY_PENDING_SHA = "pending_apk_sha"
        private const val KEY_PENDING_AT = "pending_apk_at"
        private const val PENDING_TTL_MS = 10 * 60 * 1000L
    }

    private var methodChannel: MethodChannel? = null
    private var updateEventChannel: MethodChannel? = null
    private var playerEventSink: EventChannel.EventSink? = null
    private var audioFocusListener: AudioManager.OnAudioFocusChangeListener? = null
    private var networkCallback: ConnectivityManager.NetworkCallback? = null
    private var pendingImageResult: MethodChannel.Result? = null
    private var mediaSession: MediaSession? = null
    private var currentToast: Toast? = null
    private var isActivityResumed: Boolean = false
    private var pendingInstallApkPath: String? = null
    private var pendingInstallSha256: String? = null
    private var pendingInstallDeferred: Boolean = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel = channel
        updateEventChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UPDATE_EVENT_CHANNEL)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "lvguo_mobile/player_events").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    playerEventSink = events
                    emitPlayerEvent("network", mapOf("wifi" to isUnmeteredNetwork()))
                }
                override fun onCancel(arguments: Any?) {
                    playerEventSink = null
                }
            }
        )
        try {
            val cm = getSystemService(CONNECTIVITY_SERVICE) as? ConnectivityManager
            val cb = object : ConnectivityManager.NetworkCallback() {
                override fun onAvailable(network: Network) {
                    emitPlayerEvent("network", mapOf("wifi" to isUnmeteredNetwork()))
                }
                override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) {
                    emitPlayerEvent("network", mapOf("wifi" to isUnmeteredNetwork()))
                }
                override fun onLost(network: Network) {
                    emitPlayerEvent("network", mapOf("wifi" to isUnmeteredNetwork()))
                }
            }
            networkCallback = cb
            cm?.registerNetworkCallback(
                NetworkRequest.Builder().addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET).build(),
                cb
            )
        } catch (_: Exception) {}
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getDeviceContext" -> {
                    val uiModeManager = getSystemService(android.content.Context.UI_MODE_SERVICE) as? android.app.UiModeManager
                    val uiMode = uiModeManager?.currentModeType ?: Configuration.UI_MODE_TYPE_NORMAL
                    val isCar = uiMode == Configuration.UI_MODE_TYPE_CAR ||
                        packageManager.hasSystemFeature(PackageManager.FEATURE_AUTOMOTIVE)
                    result.success(mapOf(
                        "isCar" to isCar,
                        "sdkInt" to Build.VERSION.SDK_INT,
                        "supportsPip" to (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O),
                        "smallestWidthDp" to resources.configuration.smallestScreenWidthDp
                    ))
                }
                "isHongguoInstalled" -> {
                    result.success(isPackageInstalled(HONGGUO_PKG))
                }
                "openHongguoAuth" -> {
                    val url = call.argument<String>("url") ?: ""
                    result.success(openHongguoAuth(url))
                }
                "openSmsComposer" -> {
                    val number = call.argument<String>("number") ?: ""
                    val body = call.argument<String>("body") ?: ""
                    result.success(openSmsComposer(number, body))
                }
                "pickImage" -> {
                    pendingImageResult?.success(mapOf("ok" to false, "cancelled" to true))
                    pendingImageResult = result
                    try {
                        val intent = Intent(Intent.ACTION_GET_CONTENT).apply {
                            type = "image/*"
                            addCategory(Intent.CATEGORY_OPENABLE)
                        }
                        startActivityForResult(Intent.createChooser(intent, "选择图片"), REQ_PICK_IMAGE)
                    } catch (e: Exception) {
                        pendingImageResult = null
                        result.success(mapOf("ok" to false, "error" to (e.message ?: "无法打开相册")))
                    }
                }
                "enterPip" -> {
                    val w = (call.argument<Number>("width")?.toInt() ?: 16).coerceAtLeast(1)
                    val h = (call.argument<Number>("height")?.toInt() ?: 9).coerceAtLeast(1)
                    result.success(enterPipMode(w, h))
                }
                "updateMediaSession" -> {
                    val title = call.argument<String>("title") ?: "绿果短剧"
                    val subtitle = call.argument<String>("subtitle") ?: ""
                    val isPlaying = call.argument<Boolean>("isPlaying") ?: false
                    val positionMs = call.argument<Number>("positionMs")?.toLong() ?: 0L
                    val durationMs = call.argument<Number>("durationMs")?.toLong() ?: 0L
                    updateMediaSession(title, subtitle, isPlaying, positionMs, durationMs)
                    result.success(true)
                }
                "clearMediaSession" -> {
                    clearMediaSession()
                    result.success(true)
                }
                "saveImage" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    val name = call.argument<String>("name") ?: "lvguo_${System.currentTimeMillis()}.png"
                    if (bytes == null || bytes.isEmpty()) {
                        result.success(mapOf("ok" to false, "error" to "图片数据为空"))
                    } else {
                        result.success(saveImageToGallery(bytes, name))
                    }
                }
                "getAppVersion" -> {
                    result.success(getAppVersionInfo())
                }
                "installApk" -> {
                    val path = call.argument<String>("path") ?: ""
                    val sha256 = call.argument<String>("sha256")
                    installApkFileAsync(path, sha256) { res ->
                        result.success(res)
                    }
                }
                "showToast" -> {
                    val message = call.argument<String>("message") ?: ""
                    val isLong = call.argument<Boolean>("isLong") ?: false
                    if (message.isNotEmpty()) {
                        runOnUiThread {
                            currentToast?.cancel()
                            currentToast = Toast.makeText(
                                applicationContext,
                                message,
                                if (isLong) Toast.LENGTH_LONG else Toast.LENGTH_SHORT
                            )
                            currentToast?.show()
                        }
                        result.success(true)
                    } else {
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun getAppVersionInfo(): Map<String, Any> {
        return try {
            val pi = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packageManager.getPackageInfo(packageName, PackageManager.PackageInfoFlags.of(0))
            } else {
                @Suppress("DEPRECATION")
                packageManager.getPackageInfo(packageName, 0)
            }
            val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                pi.longVersionCode.toInt()
            } else {
                @Suppress("DEPRECATION")
                pi.versionCode
            }
            mapOf("versionName" to (pi.versionName ?: "1.0.0"), "versionCode" to code)
        } catch (_: Exception) {
            mapOf("versionName" to "1.0.0", "versionCode" to 1)
        }
    }

    private fun savePendingInstall(path: String, sha256: String?) {
        pendingInstallApkPath = path
        pendingInstallSha256 = sha256
        try {
            // 使用 commit() 同步落盘：Android 8-15 开启「未知来源」权限时会杀掉并重启应用进程
            getSharedPreferences(PREFS_UPDATE, MODE_PRIVATE).edit()
                .putString(KEY_PENDING_APK, path)
                .putString(KEY_PENDING_SHA, sha256 ?: "")
                .putLong(KEY_PENDING_AT, System.currentTimeMillis())
                .commit()
        } catch (_: Exception) {}
    }

    private fun takePendingInstall(): Pair<String, String?>? {
        val memPath = pendingInstallApkPath
        val memSha = pendingInstallSha256
        if (!memPath.isNullOrBlank()) {
            clearPendingInstall()
            return memPath to memSha
        }
        return try {
            val sp = getSharedPreferences(PREFS_UPDATE, MODE_PRIVATE)
            val path = sp.getString(KEY_PENDING_APK, null)
            val sha = sp.getString(KEY_PENDING_SHA, null)
            val at = sp.getLong(KEY_PENDING_AT, 0L)
            clearPendingInstall()
            if (path.isNullOrBlank() || System.currentTimeMillis() - at > PENDING_TTL_MS) {
                null
            } else {
                path to sha?.ifBlank { null }
            }
        } catch (_: Exception) {
            clearPendingInstall()
            null
        }
    }

    private fun clearPendingInstall() {
        pendingInstallApkPath = null
        pendingInstallSha256 = null
        pendingInstallDeferred = false
        try {
            getSharedPreferences(PREFS_UPDATE, MODE_PRIVATE).edit()
                .remove(KEY_PENDING_APK)
                .remove(KEY_PENDING_SHA)
                .remove(KEY_PENDING_AT)
                .commit()
        } catch (_: Exception) {}
    }

    override fun onPause() {
        isActivityResumed = false
        super.onPause()
    }

    override fun onResume() {
        super.onResume()
        isActivityResumed = true
        requestAudioFocus()
        val wasDeferred = pendingInstallDeferred
        val pending = takePendingInstall() ?: return
        val (pendingPath, pendingSha) = pending
        if (!wasDeferred && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
            // 用户从未知来源设置页返回但未授权：已清理 pending，避免死循环
            updateEventChannel?.invokeMethod(
                "onInstallResult",
                mapOf("ok" to false, "needPermission" to true, "error" to "未允许安装未知来源应用，请开启后重试")
            )
            return
        }
        val file = File(pendingPath)
        if (!file.isFile || file.length() <= 0L) return
        installApkFileAsync(pendingPath, pendingSha) { res ->
            updateEventChannel?.invokeMethod("onInstallResult", res)
            if (res["ok"] != true && res["needPermission"] != true) {
                val err = (res["error"] as? String)?.ifBlank { null } ?: "无法调起安装器"
                Toast.makeText(applicationContext, err, Toast.LENGTH_LONG).show()
            }
        }
    }

    private fun verifyFileSha256(file: File, expectedHex: String): Boolean {
        return try {
            val md = java.security.MessageDigest.getInstance("SHA-256")
            file.inputStream().use { input ->
                val buf = ByteArray(64 * 1024)
                while (true) {
                    val n = input.read(buf)
                    if (n <= 0) break
                    md.update(buf, 0, n)
                }
            }
            val actual = md.digest().joinToString("") { "%02x".format(it) }
            actual.equals(expectedHex.trim(), ignoreCase = true)
        } catch (_: Exception) {
            false
        }
    }

    private fun installApkFileAsync(
        path: String,
        expectedSha256: String? = null,
        onDone: (Map<String, Any>) -> Unit
    ) {
        val file = File(path)
        if (!file.isFile || file.length() <= 0L) {
            onDone(mapOf("ok" to false, "error" to "安装包文件不存在"))
            return
        }
        if (expectedSha256.isNullOrBlank()) {
            onDone(launchApkInstaller(file, null))
            return
        }
        // 在后台线程校验 SHA-256，避免阻塞主线程造成掉帧或 ANR
        Thread {
            val valid = verifyFileSha256(file, expectedSha256)
            runOnUiThread {
                if (!valid) {
                    file.delete()
                    onDone(mapOf("ok" to false, "error" to "安装包校验失败，请重新下载"))
                } else {
                    onDone(launchApkInstaller(file, expectedSha256))
                }
            }
        }.start()
    }

    private fun launchApkInstaller(file: File, expectedSha256: String?): Map<String, Any> {
        if (!isActivityResumed) {
            // Android 10-15 (targetSdk=35) 后台 startActivity 会被 BAL 静默拦截，延迟到回到前台后自动拉起
            savePendingInstall(file.absolutePath, expectedSha256)
            pendingInstallDeferred = true
            return mapOf("ok" to true, "deferred" to true)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
            savePendingInstall(file.absolutePath, expectedSha256)
            val permIntent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:$packageName")
            )
            val launched = try {
                // 直接 try/catch 启动且不加 NEW_TASK，避免 Android 11+ resolveActivity 误判并保证返回直接回到本页
                startActivity(permIntent)
                true
            } catch (_: Exception) {
                try {
                    startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES))
                    true
                } catch (_: Exception) {
                    false
                }
            }
            if (launched) {
                return mapOf("ok" to false, "needPermission" to true)
            }
            clearPendingInstall()
            // 仅当 ROM 彻底裁剪未知来源设置页时，才回退到 ACTION_VIEW 让系统安装器引导授权
        }
        clearPendingInstall()
        return try {
            val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
                clipData = android.content.ClipData.newRawUri("apk", uri)
            }
            startActivity(intent)
            mapOf("ok" to true)
        } catch (e: Exception) {
            mapOf("ok" to false, "error" to (e.message ?: "无法调起安装器"))
        }
    }

    private fun enterPipMode(width: Int, height: Int): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        return try {
            // Android 限制画中画宽高比在 1:2.39 ~ 2.39:1 之间
            val ratio = width.toDouble() / height.toDouble()
            val clamped = ratio.coerceIn(0.45, 2.35)
            val rational = Rational((clamped * 1000).toInt(), 1000)
            val params = PictureInPictureParams.Builder()
                .setAspectRatio(rational)
                .build()
            enterPictureInPictureMode(params)
        } catch (_: Exception) {
            false
        }
    }

    private fun emitPlayerEvent(type: String, extra: Map<String, Any?> = emptyMap()) {
        runOnUiThread {
            playerEventSink?.success(mapOf("type" to type) + extra)
        }
    }

    private fun isUnmeteredNetwork(): Boolean {
        return try {
            val cm = getSystemService(CONNECTIVITY_SERVICE) as? ConnectivityManager ?: return false
            val caps = cm.getNetworkCapabilities(cm.activeNetwork) ?: return false
            caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ||
                caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) ||
                caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED)
        } catch (_: Exception) {
            false
        }
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent): Boolean {
        val action = when (keyCode) {
            KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, KeyEvent.KEYCODE_HEADSETHOOK -> "toggle"
            KeyEvent.KEYCODE_MEDIA_PLAY -> "play"
            KeyEvent.KEYCODE_MEDIA_PAUSE -> "pause"
            KeyEvent.KEYCODE_MEDIA_NEXT -> "next"
            KeyEvent.KEYCODE_MEDIA_PREVIOUS -> "prev"
            else -> null
        }
        if (action != null) {
            methodChannel?.invokeMethod("onMediaAction", mapOf("action" to action))
            return true
        }
        return super.onKeyDown(keyCode, event)
    }

    private fun requestAudioFocus() {
        if (audioFocusListener == null) {
            audioFocusListener = AudioManager.OnAudioFocusChangeListener { change ->
                when (change) {
                    AudioManager.AUDIOFOCUS_GAIN ->
                        emitPlayerEvent("audioFocus", mapOf("hasFocus" to true, "permanent" to false))
                    AudioManager.AUDIOFOCUS_LOSS ->
                        emitPlayerEvent("audioFocus", mapOf("hasFocus" to false, "permanent" to true))
                    AudioManager.AUDIOFOCUS_LOSS_TRANSIENT,
                    AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK ->
                        emitPlayerEvent("audioFocus", mapOf("hasFocus" to false, "permanent" to false))
                }
            }
        }
        try {
            val am = getSystemService(AUDIO_SERVICE) as? AudioManager ?: return
            am.requestAudioFocus(audioFocusListener, AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN)
        } catch (_: Exception) {}
    }

    override fun onTopResumedActivityChanged(isTopResumedActivity: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            super.onTopResumedActivityChanged(isTopResumedActivity)
        }
        emitPlayerEvent("topResumed", mapOf("active" to isTopResumedActivity))
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        methodChannel?.invokeMethod("onPipChanged", isInPictureInPictureMode)
        emitPlayerEvent("pip", mapOf("active" to isInPictureInPictureMode))
    }

    private fun ensureMediaSession(): MediaSession {
        mediaSession?.let { return it }
        val session = MediaSession(this, "LvguoMediaSession")
        session.setCallback(object : MediaSession.Callback() {
            override fun onPlay() {
                runOnUiThread { methodChannel?.invokeMethod("onMediaAction", mapOf("action" to "play")) }
            }
            override fun onPause() {
                runOnUiThread { methodChannel?.invokeMethod("onMediaAction", mapOf("action" to "pause")) }
            }
            override fun onSkipToNext() {
                runOnUiThread { methodChannel?.invokeMethod("onMediaAction", mapOf("action" to "next")) }
            }
            override fun onSkipToPrevious() {
                runOnUiThread { methodChannel?.invokeMethod("onMediaAction", mapOf("action" to "prev")) }
            }
            override fun onSeekTo(pos: Long) {
                runOnUiThread {
                    methodChannel?.invokeMethod("onMediaAction", mapOf("action" to "seek", "positionMs" to pos))
                }
            }
        })
        session.isActive = true
        mediaSession = session
        return session
    }

    private fun updateMediaSession(
        title: String,
        subtitle: String,
        isPlaying: Boolean,
        positionMs: Long,
        durationMs: Long
    ) {
        try {
            val session = ensureMediaSession()
            val meta = MediaMetadata.Builder()
                .putString(MediaMetadata.METADATA_KEY_TITLE, title)
                .putString(MediaMetadata.METADATA_KEY_ARTIST, subtitle.ifEmpty { "绿果" })
                .putLong(MediaMetadata.METADATA_KEY_DURATION, durationMs.coerceAtLeast(0L))
                .build()
            session.setMetadata(meta)

            val actions = PlaybackState.ACTION_PLAY or
                PlaybackState.ACTION_PAUSE or
                PlaybackState.ACTION_PLAY_PAUSE or
                PlaybackState.ACTION_SKIP_TO_NEXT or
                PlaybackState.ACTION_SKIP_TO_PREVIOUS or
                PlaybackState.ACTION_SEEK_TO
            val state = PlaybackState.Builder()
                .setActions(actions)
                .setState(
                    if (isPlaying) PlaybackState.STATE_PLAYING else PlaybackState.STATE_PAUSED,
                    positionMs.coerceAtLeast(0L),
                    if (isPlaying) 1.0f else 0.0f
                )
                .build()
            session.setPlaybackState(state)
            if (!session.isActive) session.isActive = true
        } catch (_: Exception) {
        }
    }

    private fun clearMediaSession() {
        try {
            mediaSession?.isActive = false
            mediaSession?.release()
            mediaSession = null
        } catch (_: Exception) {
        }
    }

    private fun saveImageToGallery(bytes: ByteArray, name: String): Map<String, Any> {
        return try {
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, name)
                put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    put(MediaStore.Images.Media.RELATIVE_PATH, Environment.DIRECTORY_PICTURES + "/Lvguo")
                    put(MediaStore.Images.Media.IS_PENDING, 1)
                }
            }
            val uri = contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                ?: return mapOf("ok" to false, "error" to "无法写入相册")
            contentResolver.openOutputStream(uri)?.use { out ->
                out.write(bytes)
                out.flush()
            } ?: return mapOf("ok" to false, "error" to "无法打开相册输出流")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val done = ContentValues().apply { put(MediaStore.Images.Media.IS_PENDING, 0) }
                contentResolver.update(uri, done, null, null)
            }
            mapOf("ok" to true)
        } catch (e: Exception) {
            mapOf("ok" to false, "error" to (e.message ?: "保存失败"))
        }
    }

    override fun onDestroy() {
        try {
            val am = getSystemService(AUDIO_SERVICE) as? AudioManager
            am?.abandonAudioFocus(audioFocusListener)
        } catch (_: Exception) {}
        try {
            val cm = getSystemService(CONNECTIVITY_SERVICE) as? ConnectivityManager
            networkCallback?.let { cm?.unregisterNetworkCallback(it) }
        } catch (_: Exception) {}
        clearMediaSession()
        super.onDestroy()
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == REQ_PICK_IMAGE) {
            val res = pendingImageResult
            pendingImageResult = null
            if (res == null) return
            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null) {
                res.success(mapOf("ok" to false, "cancelled" to true))
                return
            }
            Thread {
                val payload = readAndCompressImage(uri)
                runOnUiThread { res.success(payload) }
            }.start()
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    private fun readAndCompressImage(uri: Uri): Map<String, Any> {
        return try {
            val raw = contentResolver.openInputStream(uri)?.use { it.readBytes() }
                ?: return mapOf("ok" to false, "error" to "无法读取图片")
            val bmp = BitmapFactory.decodeByteArray(raw, 0, raw.size)
            val finalBytes: ByteArray
            if (bmp != null) {
                val maxSide = max(bmp.width, bmp.height)
                val target = if (maxSide > 1280) {
                    val scale = 1280f / maxSide
                    Bitmap.createScaledBitmap(
                        bmp,
                        (bmp.width * scale).toInt().coerceAtLeast(1),
                        (bmp.height * scale).toInt().coerceAtLeast(1),
                        true
                    )
                } else {
                    bmp
                }
                val bos = ByteArrayOutputStream()
                target.compress(Bitmap.CompressFormat.JPEG, 82, bos)
                if (target !== bmp) target.recycle()
                bmp.recycle()
                finalBytes = bos.toByteArray()
            } else {
                finalBytes = raw
            }
            mapOf(
                "ok" to true,
                "data" to Base64.encodeToString(finalBytes, Base64.NO_WRAP),
                "name" to "comment_${System.currentTimeMillis()}.jpg",
                "mime" to "image/jpeg"
            )
        } catch (e: Exception) {
            mapOf("ok" to false, "error" to (e.message ?: "读取图片失败"))
        }
    }

    private fun isPackageInstalled(pkg: String): Boolean {
        return try {
            packageManager.getPackageInfo(pkg, 0)
            true
        } catch (_: PackageManager.NameNotFoundException) {
            false
        }
    }

    private fun openHongguoAuth(openUrl: String): Map<String, Any> {
        if (openUrl.isBlank()) {
            return mapOf("ok" to false, "error" to "授权链接为空")
        }
        val installed = isPackageInstalled(HONGGUO_PKG)
        if (installed) {
            val encoded = Uri.encode(openUrl)
            val candidates = listOf(
                Intent(Intent.ACTION_VIEW, Uri.parse("dragon8662://webview?url=$encoded")).apply {
                    setPackage(HONGGUO_PKG)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                },
                Intent(Intent.ACTION_VIEW, Uri.parse("dragonread://webview?url=$encoded")).apply {
                    setPackage(HONGGUO_PKG)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                },
                Intent(Intent.ACTION_VIEW, Uri.parse(openUrl)).apply {
                    setPackage(HONGGUO_PKG)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
            )
            for (intent in candidates) {
                try {
                    if (intent.resolveActivity(packageManager) != null) {
                        startActivity(intent)
                        return mapOf("ok" to true, "mode" to "hongguo")
                    }
                } catch (_: Exception) {
                }
            }
        }
        return try {
            val fallback = Intent(Intent.ACTION_VIEW, Uri.parse(openUrl)).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(fallback)
            mapOf("ok" to true, "mode" to if (installed) "system" else "browser")
        } catch (e: Exception) {
            mapOf("ok" to false, "error" to (e.message ?: "无法调起授权页面"))
        }
    }

    private fun openSmsComposer(number: String, body: String): Map<String, Any> {
        if (number.isBlank()) {
            return mapOf("ok" to false, "error" to "收信号码为空")
        }
        return try {
            val intent = Intent(Intent.ACTION_SENDTO, Uri.parse("smsto:$number")).apply {
                putExtra("sms_body", body)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            mapOf("ok" to true)
        } catch (e: Exception) {
            mapOf("ok" to false, "error" to (e.message ?: "无法打开系统短信应用"))
        }
    }
}
