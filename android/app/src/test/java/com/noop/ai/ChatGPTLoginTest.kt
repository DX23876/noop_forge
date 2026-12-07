package com.noop.ai

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * The loopback listener of Sign in with ChatGPT reads one request line and acts only on a GET. Same rule as
 * `ChatGPTLoginController.requestTarget` on Apple.
 */
class ChatGPTLoginTest {

    @Test
    fun readsTheTargetOfAGet() {
        assertEquals("/auth/callback?code=a&state=b",
            ChatGPTLogin.requestTarget("GET /auth/callback?code=a&state=b HTTP/1.1"))
    }

    @Test
    fun ignoresOtherMethodsAndEmptyLines() {
        assertNull(ChatGPTLogin.requestTarget("POST /auth/callback HTTP/1.1"))
        assertNull(ChatGPTLogin.requestTarget(""))
        assertNull(ChatGPTLogin.requestTarget(null))
    }
}
