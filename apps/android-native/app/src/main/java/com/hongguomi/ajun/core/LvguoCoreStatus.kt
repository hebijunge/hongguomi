package com.hongguomi.ajun.core

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import org.json.JSONObject

data class CoreUpdateSnapshot(
    val version: String = "",
    val abiVersion: Int = 0,
    val target: String = "",
    val channel: String = "",
    val ready: Boolean = false,
    val error: String = "",
)

object LvguoCoreStatus {
    private val mutable = MutableStateFlow(CoreUpdateSnapshot())
    val state = mutable.asStateFlow()

    fun refresh() {
        if (!LvguoCoreHost.isReady) return
        val info = runCatching { LvguoCoreHost.call("core.info") }.getOrNull()
        val st = runCatching { LvguoCoreHost.call("core.update.status") }.getOrNull()
        mutable.value = CoreUpdateSnapshot(
            version = st?.optString("version", "")?.ifBlank { info?.optString("version", "") ?: "" } ?: "",
            abiVersion = (st?.optInt("abiVersion", 0) ?: 0).takeIf { it != 0 }
                ?: info?.optInt("abiVersion", 0) ?: 0,
            target = st?.optString("target", "")?.ifBlank { info?.optString("target", "") ?: "" } ?: "",
            channel = st?.optString("channel", "") ?: "",
            ready = st?.optBoolean("ready", false) ?: false,
            error = st?.optString("error", "") ?: "",
        )
    }
}
