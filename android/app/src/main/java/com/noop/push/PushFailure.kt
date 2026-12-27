package com.noop.push

import android.content.Context
import com.noop.R
import java.io.EOFException
import java.io.IOException
import java.io.InterruptedIOException
import java.net.ConnectException
import java.net.NoRouteToHostException
import java.net.SocketException
import java.net.SocketTimeoutException
import java.net.UnknownHostException
import java.security.cert.CertificateException
import javax.net.ssl.SSLException
import javax.net.ssl.SSLHandshakeException
import javax.net.ssl.SSLPeerUnverifiedException

enum class PushFailureCode {
    DNS_LOOKUP,
    TLS_CERTIFICATE,
    TLS_HANDSHAKE,
    NETWORK_TIMEOUT,
    CONNECTION_REFUSED,
    NETWORK_UNREACHABLE,
    CONNECTION_RESET,
    NETWORK_IO,
    HTTP_AUTH,
    HTTP_NOT_FOUND,
    HTTP_TIMEOUT,
    HTTP_TOO_LARGE,
    HTTP_MEDIA_TYPE,
    HTTP_PROTOCOL_REJECTED,
    HTTP_RATE_LIMIT,
    HTTP_SERVER,
    HTTP_CLIENT,
    CAPABILITIES_INVALID,
    ACK_INVALID,
    LOCAL_DATA,
    LOCAL_DATABASE,
    INBOX_INVALID,
    LOCAL_DAY_TOO_LARGE,
}

data class PushFailure(
    val code: PushFailureCode,
    val httpStatus: Int? = null,
    val receiverCode: String? = null,
) {
    val safeCode: String get() = buildString {
        append(code.name.lowercase())
        httpStatus?.let { append(":http_").append(it) }
        receiverCode?.let { append(":receiver_").append(it) }
    }
    // Which codes retry and how an HTTP status maps to a code are decided in the core (`PushFailure.swift`,
    // `Packages/StrandPush`); Android only classifies its own transport exceptions below.
}

/** Carries only a stable category; the platform cause is never rendered or persisted. */
class PushTransportException(
    val failure: PushFailure,
    cause: Throwable? = null,
) : IOException(failure.safeCode, cause)

internal fun classifyPushTransportFailure(throwable: Throwable): PushFailure {
    val causes = mutableListOf<Throwable>()
    var current: Throwable? = throwable
    while (current != null && causes.size < 16 && current !in causes) {
        causes += current
        current = current.cause
    }
    fun has(type: Class<out Throwable>) = causes.any(type::isInstance)
    fun messageContains(vararg needles: String) = causes.any { cause ->
        val message = cause.message.orEmpty().lowercase()
        needles.any(message::contains)
    }
    val code = when {
        has(UnknownHostException::class.java) -> PushFailureCode.DNS_LOOKUP
        has(SSLPeerUnverifiedException::class.java) || has(CertificateException::class.java) ->
            PushFailureCode.TLS_CERTIFICATE
        has(SSLHandshakeException::class.java) || has(SSLException::class.java) -> PushFailureCode.TLS_HANDSHAKE
        has(SocketTimeoutException::class.java) || has(InterruptedIOException::class.java) ->
            PushFailureCode.NETWORK_TIMEOUT
        has(NoRouteToHostException::class.java) || messageContains("no route", "unreachable") ->
            PushFailureCode.NETWORK_UNREACHABLE
        has(ConnectException::class.java) && messageContains("refused", "econnrefused") ->
            PushFailureCode.CONNECTION_REFUSED
        has(EOFException::class.java) ||
            (has(SocketException::class.java) && messageContains("reset", "broken pipe", "unexpected end")) ->
            PushFailureCode.CONNECTION_RESET
        else -> PushFailureCode.NETWORK_IO
    }
    return PushFailure(code)
}

/**
 * Wording for a refused destination. Kept beside [pushFailureMessage] so both user-facing message
 * taxonomies resolve the same way; [PushEndpointPolicy] itself stays free of Android types.
 */
internal fun pushEndpointProblemMessage(
    context: Context,
    problem: PushEndpointPolicy.Problem,
): String = when (problem) {
    PushEndpointPolicy.Problem.MALFORMED_URL -> context.getString(R.string.push_endpoint_error_malformed)
    PushEndpointPolicy.Problem.MISSING_SCHEME -> context.getString(R.string.push_endpoint_error_missing_scheme)
    PushEndpointPolicy.Problem.UNSUPPORTED_SCHEME ->
        context.getString(R.string.push_endpoint_error_unsupported_scheme)
    PushEndpointPolicy.Problem.USER_INFO_NOT_ALLOWED -> context.getString(R.string.push_endpoint_error_user_info)
    PushEndpointPolicy.Problem.FRAGMENT_NOT_ALLOWED -> context.getString(R.string.push_endpoint_error_fragment)
    PushEndpointPolicy.Problem.MISSING_HOST -> context.getString(R.string.push_endpoint_error_missing_host)
    PushEndpointPolicy.Problem.INVALID_HOST -> context.getString(R.string.push_endpoint_error_invalid_host)
    PushEndpointPolicy.Problem.INVALID_PORT -> context.getString(R.string.push_endpoint_error_invalid_port)
    PushEndpointPolicy.Problem.HTTP_REQUIRES_LOCAL_ADDRESS ->
        context.getString(R.string.push_endpoint_error_http_requires_local)
}

/** The cause and what to check, in the core's words (`PushFailureText`), the same on both phones. */
internal fun pushFailureMessage(failure: PushFailure): String =
    CorePushBridge.failureText(failure) ?: failure.safeCode
