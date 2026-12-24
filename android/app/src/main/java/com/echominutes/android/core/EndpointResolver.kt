package com.echominutes.android.core

import java.net.URI

/** 与 iOS EndpointResolver 对齐：兼容 Base URL 与完整 /chat/completions 地址，保留 query。 */
object EndpointResolver {
    fun chatCompletionsURL(from raw: String): String? {
        val trimmed = raw.trim()
        if (trimmed.isEmpty()) return null
        return try {
            val uri = URI(trimmed)
            val scheme = uri.scheme?.lowercase()
            val host = uri.host
            if ((scheme != "http" && scheme != "https") || host.isNullOrEmpty()) return null

            var path = uri.path ?: ""
            while (path.endsWith("/")) path = path.dropLast(1)
            if (!path.lowercase().endsWith("/chat/completions")) {
                path += "/chat/completions"
            }
            if (!path.startsWith("/")) path = "/" + path

            val query = uri.query?.let { "?$it" } ?: ""
            val port = if (uri.port != -1) ":${uri.port}" else ""
            "${scheme}://${host}${port}${path}${query}"
        } catch (_: Exception) {
            null
        }
    }

    fun isValidBaseURL(raw: String): Boolean = chatCompletionsURL(from = raw) != null
}
