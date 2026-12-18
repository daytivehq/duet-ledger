package com.daytive.duetledger

import java.net.URI
import java.util.Locale

@ConsistentCopyVisibility
internal data class ServerAddress private constructor(val origin: String) {
    // Android adds a trailing slash in some origin and navigation callbacks.
    fun permits(url: String): Boolean = originOf(url) == origin

    companion object {
        private val debugHosts = setOf("localhost", "127.0.0.1", "10.0.2.2")

        fun parse(input: String, allowDebugHttp: Boolean = false): ServerAddress? {
            val trimmed = input.trim()
            if (trimmed.isEmpty()) return null
            val value = if ("://" in trimmed) trimmed else "https://$trimmed"
            val url = parseUri(value) ?: return null
            if (url.rawPath !in listOf("", "/") || url.rawQuery != null || url.rawFragment != null) return null
            val origin = originOf(value) ?: return null
            if (origin.startsWith("http:") && (!allowDebugHttp || url.host !in debugHosts)) return null
            return ServerAddress(origin)
        }

        private fun parseUri(value: String): URI? = runCatching { URI(value) }.getOrNull()

        private fun originOf(value: String): String? {
            val url = parseUri(value) ?: return null
            val scheme = url.scheme?.lowercase(Locale.ROOT)
            val host = url.host?.lowercase(Locale.ROOT) ?: return null
            if (scheme !in setOf("https", "http") || url.rawUserInfo != null) return null
            if (url.port != -1 && url.port !in 1..65535) return null
            val defaultPort = if (scheme == "https") 443 else 80
            val port = if (url.port == -1 || url.port == defaultPort) "" else ":${url.port}"
            return "$scheme://$host$port"
        }
    }
}
