package com.noop.ui

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.os.Handler
import android.os.Looper
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.min
import kotlin.math.sin

/**
 * The sound of the beat: one soft click, repeated at the length of a step, beside the music and never instead of it (no audio focus
 * is asked for). The sound hardware repeats it, so it does not stumble when the app is busy or the screen is locked. The iPhone's
 * `StepBeatPlayer`.
 *
 * It stops by itself when nobody asks for it any more: [play] has to be called again and again, so no way of ending a workout can
 * leave it running. A call or headphones pulled out stop it too.
 *
 * Analysis migration required: no.
 */
internal class StepBeatPlayer {
    private var track: AudioTrack? = null
    private var playing: Double? = null
    private var app: Context? = null
    private val main = Handler(Looper.getMainLooper())
    private val giveUp = Runnable { stop() }
    private val pulledOut = object : BroadcastReceiver() { override fun onReceive(context: Context, intent: Intent) { stop() } }

    @Synchronized fun play(context: Context, interval: Double) {
        main.removeCallbacks(giveUp); main.postDelayed(giveUp, 3_000)
        val audio = context.getSystemService(AudioManager::class.java)
        if (interval.isNaN() || interval <= 0.2 || interval >= 2 || audio == null || audio.mode != AudioManager.MODE_NORMAL) { stop(); return }
        playing?.let { if (abs(it - interval) < 0.001 && track?.playState == AudioTrack.PLAYSTATE_PLAYING) return }
        stop()
        main.postDelayed(giveUp, 3_000)
        runCatching {
            val sound = click(interval)
            val made = AudioTrack.Builder()
                .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
                .setAudioFormat(AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT).setSampleRate(RATE).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build())
                .setTransferMode(AudioTrack.MODE_STATIC).setBufferSizeInBytes(sound.size * 2).build()
            made.write(sound, 0, sound.size)
            made.setLoopPoints(0, sound.size, -1)
            made.play()
            track = made; playing = interval
            app = context.applicationContext.also { it.registerReceiver(pulledOut, IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY)) }
        }
    }

    @Synchronized fun stop() {
        main.removeCallbacks(giveUp)
        track?.let { runCatching { it.stop() }; it.release() }
        track = null; playing = null
        app?.let { runCatching { it.unregisterReceiver(pulledOut) } }
        app = null
    }

    /** One step long: a short soft tone at its start, silence after it. */
    private fun click(interval: Double): ShortArray = ShortArray((interval * RATE).toInt()) { i ->
        val t = i.toDouble() / RATE
        if (t >= 0.05) 0 else (0.5 * min(1.0, t / 0.002) * exp(-t * 90) * sin(2 * PI * 1_050 * t) * Short.MAX_VALUE).toInt().toShort()
    }

    private companion object { const val RATE = 44_100 }
}
