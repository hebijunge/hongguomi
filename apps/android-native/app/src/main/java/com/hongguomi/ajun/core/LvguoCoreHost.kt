package com.hongguomi.ajun.core

import android.content.Context
import ink.pengfei.lvguo.core.CoreBridge
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException

/**
 * 红果迷 Core 适配层。
 *
 * 所有上游协议、签名、设备注册、CENC 解密与本地媒体服务都由 Rust Core 提供；
 * UI 只消费 action 返回的 JSON。Java 旧核心暂作兜底，验证完成后可移除。
 */
object LvguoCoreHost {
    @Volatile
    private var ready = false

    @Synchronized
    fun init(context: Context) {
        if (ready) return
        CoreBridge.init(context.applicationContext, "android", "disabled")
        ready = true
    }

    val isReady: Boolean get() = ready

    fun call(action: String, params: JSONObject = JSONObject()): JSONObject {
        if (!ready) throw IOException("Core 尚未初始化")
        return CoreBridge.call(action, params)
    }

    fun call(action: String, vararg pairs: Pair<String, Any?>): JSONObject {
        val obj = JSONObject()
        for ((key, value) in pairs) {
            if (value != null) obj.put(key, value)
        }
        return call(action, obj)
    }

    fun mediaUrl(vid: String, quality: String = ""): String {
        if (vid.isBlank()) return ""
        val data = call("play", "vid" to vid, "q" to quality)
        return data.optString("playUrl", "")
            .ifBlank { data.optString("url", "") }
            .ifBlank { data.optString("mediaUrl", "") }
    }

    fun stringArray(value: Any?): List<String> = when (value) {
        is JSONArray -> (0 until value.length()).mapNotNull { value.optString(it, "").takeIf { s -> s.isNotBlank() } }
        is String -> value.split(',').map { it.trim() }.filter { it.isNotEmpty() }
        else -> emptyList()
    }
}
