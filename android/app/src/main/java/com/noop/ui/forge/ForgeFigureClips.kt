package com.noop.ui.forge

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.SurfaceTexture
import android.media.MediaPlayer
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLContext
import android.opengl.EGLDisplay
import android.opengl.EGLSurface
import android.opengl.GLES11Ext
import android.opengl.GLES20
import android.os.Handler
import android.os.HandlerThread
import android.view.Surface
import android.view.TextureView
import com.noop.BuildConfig
import org.json.JSONObject
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer

/** One clip of a figure as `Tools/figure_clips.py` describes it (iOS `FigureClips.Clip`). */
internal class FigureClip(val name: String, val frames: Int, val width: Int, val height: Int, val anchor: Int, val floor: Int, val way: FloatArray) {
    /** How far it carries the figure, in points. */
    val total: Float get() = way.lastOrNull() ?: 0f

    /** Where it is after [frame] frames, between two values where the screen is faster than the clip. */
    fun moved(frame: Float): Float {
        val f = maxOf(0f, frame)
        val i = f.toInt()
        return if (i + 1 >= way.size) total else way[i] + (way[i + 1] - way[i]) * (f - i)
    }
}

/**
 * The clips of one figure: `clips.json` and one `<name>-packed.mp4` each, the colour in the left half and the alpha as grey in the
 * right, since Android decodes no video with alpha. A figure without them shows its still.
 *
 * Analysis migration required: no.
 */
internal class FigureClips private constructor(val pixelsPerPoint: Float, val framesPerSecond: Float, val all: List<FigureClip>,
                                               private val folder: File?, private val assets: String?) {
    /** The named clips in order; one the figure does not have is left out. */
    fun clips(names: List<String>): List<FigureClip> = names.mapNotNull { n -> all.firstOrNull { it.name == n } }

    /** Whether it can walk: without the whole way the still comes and goes by itself. */
    fun has(names: List<String>): Boolean = names.isNotEmpty() && clips(names).size == names.size

    /** A picture that holds every clip with the figure in its middle, in points. [below] is what lies under the soles. */
    class Stage(val width: Float, val height: Float, val below: Float)
    val stage: Stage = Stage(
        width = 2 * all.maxOf { maxOf(it.anchor, it.width - it.anchor) } / pixelsPerPoint,
        height = (all.maxOf { it.floor } + all.maxOf { it.height - it.floor }) / pixelsPerPoint,
        below = all.maxOf { it.height - it.floor } / pixelsPerPoint)

    fun open(context: Context, clip: FigureClip, player: MediaPlayer) {
        val file = "${clip.name}-packed.mp4"
        if (folder != null) player.setDataSource(File(folder, file).path)
        else context.assets.openFd("$assets/$file").use { player.setDataSource(it.fileDescriptor, it.startOffset, it.length) }
    }

    companion object {
        /** The app's own folder `figure/<who>` once clips are final. A debug build looks first in the app's outer files folder
         *  (`Android/data/<app>/files/figure/<who>`), so clips can be seen without being part of the app. Blocking. */
        fun load(context: Context, person: String): FigureClips? {
            if (BuildConfig.DEBUG) {
                val folder = context.getExternalFilesDir("figure")?.let { File(it, person) }
                if (folder != null && File(folder, "clips.json").exists()) return parse(File(folder, "clips.json").readText(), folder, null)
            }
            val text = runCatching { context.assets.open("figure/$person/clips.json").bufferedReader().use { it.readText() } }.getOrNull() ?: return null
            return parse(text, null, "figure/$person")
        }

        internal fun parse(text: String, folder: File?, assets: String?): FigureClips? = runCatching {
            val book = JSONObject(text)
            val clips = book.getJSONArray("clips").jsonItems().map { c ->
                val way = c.getJSONArray("way")
                FigureClip(c.getString("name"), c.getInt("frames"), c.getInt("width"), c.getInt("height"), c.getInt("anchor"), c.getInt("floor"),
                           FloatArray(way.length()) { way.getDouble(it).toFloat() })
            }
            FigureClips(book.getDouble("pixelsPerPoint").toFloat(), book.getDouble("framesPerSecond").toFloat(), clips, folder, assets)
                .takeIf { clips.isNotEmpty() && it.pixelsPerPoint > 0 && it.framesPerSecond > 0 }
        }.getOrNull()
    }
}

/** Clips to be played one after another. One that [arrives] ends where the figure stands. */
internal class FigureWay(val book: FigureClips, val clips: List<FigureClip>, arrives: Boolean) {
    /** Where the first one begins, in points from the place the figure stands at. */
    val start: Float = if (arrives) -clips.sumOf { it.total.toDouble() }.toFloat() else 0f
}

/**
 * Plays a [FigureWay]: the hardware decoder writes into a texture, a small shader puts colour and alpha together, and the next clip is
 * prepared while one runs, so there is no gap between two. Everything but the callbacks happens on a thread of its own; [onClip] says
 * on the main thread that a clip's first picture stands there, [onEnd] that the last one is over or could not be played.
 */
@SuppressLint("ViewConstructor")
internal class FigureClipView(context: Context, private val run: FigureWay, private val onClip: (Int) -> Unit, private val onEnd: () -> Unit) :
    TextureView(context), TextureView.SurfaceTextureListener {

    private val thread = HandlerThread("figure").apply { start() }
    private val gl = Handler(thread.looper)
    private var over = false

    private var display: EGLDisplay = EGL14.EGL_NO_DISPLAY
    private var egl: EGLContext = EGL14.EGL_NO_CONTEXT
    private var target: EGLSurface = EGL14.EGL_NO_SURFACE
    private var program = 0
    private var high = 0
    private var now: Running? = null
    private var next: Running? = null

    /** One clip with its own player and texture. */
    private inner class Running(val index: Int) {
        val clip = run.clips[index]
        val texture = IntArray(1).also {
            GLES20.glGenTextures(1, it, 0)
            GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, it[0])
            GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR)
            GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR)
            GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE)
            GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE)
        }[0]
        val pictures = SurfaceTexture(texture)
        val surface = Surface(pictures)
        val player = MediaPlayer()
        val matrix = FloatArray(16)
        var ready = false
        var wanted = false

        init {
            pictures.setOnFrameAvailableListener({ picture(this) }, gl)
            // Made on the thread with a looper, the player answers there too.
            player.setOnPreparedListener { ready = true; if (wanted) player.start() }
            player.setOnErrorListener { _, _, _ -> end(); true }
            player.setVolume(0f, 0f)
            player.setSurface(surface)
            runCatching { run.book.open(context, clip, player); player.prepareAsync() }.onFailure { gl.post { end() } }
        }

        fun start() { wanted = true; if (ready) player.start() }

        fun release() {
            runCatching { player.release() }
            surface.release()
            pictures.release()
            GLES20.glDeleteTextures(1, intArrayOf(texture), 0)
        }
    }

    init {
        isOpaque = false
        surfaceTextureListener = this
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
    }

    override fun onSurfaceTextureAvailable(surface: SurfaceTexture, width: Int, height: Int) {
        high = height
        gl.post {
            if (over) return@post
            if (!runCatching { open(surface) }.getOrDefault(false)) return@post end()
            next = Running(0).also { it.start() }
            // A clip that cannot be played must not leave an empty place.
            gl.postDelayed({ if (now == null) end() }, PATIENCE_MS)
        }
    }

    override fun onSurfaceTextureSizeChanged(surface: SurfaceTexture, width: Int, height: Int) { gl.post { high = height } }
    override fun onSurfaceTextureUpdated(surface: SurfaceTexture) = Unit

    override fun onSurfaceTextureDestroyed(surface: SurfaceTexture): Boolean {
        // The app left the screen in the middle of a clip: the still stands there when it comes back.
        gl.post { end() }
        release { surface.release() }
        return false
    }

    fun release() = release {}

    private var released = false
    private fun release(after: () -> Unit) {
        if (released) return
        released = true
        gl.post {
            over = true
            close()
            after()
            thread.quitSafely()
        }
    }

    private fun end() {
        if (over) return
        over = true
        post { onEnd() }
    }

    // MARK: Drawing

    /** A picture of [from] arrived: the next clip's first one takes the place of the one before. */
    private fun picture(from: Running) {
        if (over && from !== now) return
        if (from === next) {
            now?.release()
            now = from
            next = null
            follow(from)
            post { onClip(from.index) }
        }
        if (from !== now) return
        runCatching { draw(from) }.onFailure { end() }
    }

    /** What comes after [running], started a moment early because its first picture takes that long. */
    private fun follow(running: Running) {
        val lasts = (running.clip.frames * 1000 / run.book.framesPerSecond).toLong()
        if (running.index + 1 < run.clips.size) {
            next = Running(running.index + 1)
            gl.postDelayed({ if (!over) next?.takeIf { it.index == running.index + 1 }?.start() }, maxOf(0L, lasts - EARLY_MS))
            gl.postDelayed({ if (now === running) end() }, lasts + PATIENCE_MS)
        } else gl.postDelayed({ end() }, lasts)
    }

    private fun draw(r: Running) {
        r.pictures.updateTexImage()
        r.pictures.getTransformMatrix(r.matrix)
        val scale = high / run.book.stage.height / run.book.pixelsPerPoint
        val below = run.book.stage.below * run.book.pixelsPerPoint
        val left = run.book.stage.width / 2 * run.book.pixelsPerPoint - r.clip.anchor
        GLES20.glClearColor(0f, 0f, 0f, 0f)
        GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT)
        // From the bottom, as OpenGL counts.
        GLES20.glViewport((left * scale).toInt(), ((below - (r.clip.height - r.clip.floor)) * scale).toInt(), (r.clip.width * scale).toInt(), (r.clip.height * scale).toInt())
        GLES20.glUseProgram(program)
        GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, r.texture)
        GLES20.glUniformMatrix4fv(GLES20.glGetUniformLocation(program, "m"), 1, false, r.matrix, 0)
        val p = GLES20.glGetAttribLocation(program, "p")
        GLES20.glEnableVertexAttribArray(p)
        GLES20.glVertexAttribPointer(p, 2, GLES20.GL_FLOAT, false, 0, CORNERS)
        GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
        EGL14.eglSwapBuffers(display, target)
    }

    private fun open(surface: SurfaceTexture): Boolean {
        display = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
        val version = IntArray(2)
        if (!EGL14.eglInitialize(display, version, 0, version, 1)) return false
        val wants = intArrayOf(EGL14.EGL_RED_SIZE, 8, EGL14.EGL_GREEN_SIZE, 8, EGL14.EGL_BLUE_SIZE, 8, EGL14.EGL_ALPHA_SIZE, 8,
                               EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT, EGL14.EGL_NONE)
        val configs = arrayOfNulls<EGLConfig>(1)
        val count = IntArray(1)
        if (!EGL14.eglChooseConfig(display, wants, 0, configs, 0, 1, count, 0) || count[0] == 0) return false
        egl = EGL14.eglCreateContext(display, configs[0], EGL14.EGL_NO_CONTEXT, intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE), 0)
        target = EGL14.eglCreateWindowSurface(display, configs[0], surface, intArrayOf(EGL14.EGL_NONE), 0)
        if (!EGL14.eglMakeCurrent(display, target, target, egl)) return false
        program = GLES20.glCreateProgram()
        for ((kind, source) in listOf(GLES20.GL_VERTEX_SHADER to VERTEX, GLES20.GL_FRAGMENT_SHADER to FRAGMENT)) {
            val shader = GLES20.glCreateShader(kind)
            GLES20.glShaderSource(shader, source)
            GLES20.glCompileShader(shader)
            GLES20.glAttachShader(program, shader)
        }
        GLES20.glLinkProgram(program)
        val linked = IntArray(1)
        GLES20.glGetProgramiv(program, GLES20.GL_LINK_STATUS, linked, 0)
        return linked[0] != 0
    }

    private fun close() {
        now?.release(); next?.release()
        now = null; next = null
        if (display == EGL14.EGL_NO_DISPLAY) return
        EGL14.eglMakeCurrent(display, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
        if (target != EGL14.EGL_NO_SURFACE) EGL14.eglDestroySurface(display, target)
        if (egl != EGL14.EGL_NO_CONTEXT) EGL14.eglDestroyContext(display, egl)
        EGL14.eglReleaseThread()
        display = EGL14.EGL_NO_DISPLAY
    }

    private companion object {
        const val PATIENCE_MS = 1_500L
        const val EARLY_MS = 40L
        val CORNERS: FloatBuffer = ByteBuffer.allocateDirect(32).order(ByteOrder.nativeOrder()).asFloatBuffer().apply {
            put(floatArrayOf(-1f, -1f, 1f, -1f, -1f, 1f, 1f, 1f)); position(0)
        }
        const val VERTEX = """
            attribute vec2 p;
            uniform mat4 m;
            varying vec2 c;
            varying vec2 a;
            void main() {
                vec2 t = p * 0.5 + 0.5;
                c = (m * vec4(t.x * 0.5, t.y, 0.0, 1.0)).xy;
                a = (m * vec4(0.5 + t.x * 0.5, t.y, 0.0, 1.0)).xy;
                gl_Position = vec4(p, 0.0, 1.0);
            }"""
        /** The colour comes multiplied by the alpha already, which is what a TextureView expects. */
        const val FRAGMENT = """#extension GL_OES_EGL_image_external : require
            precision mediump float;
            uniform samplerExternalOES s;
            varying vec2 c;
            varying vec2 a;
            void main() {
                float seen = texture2D(s, a).r;
                gl_FragColor = vec4(min(texture2D(s, c).rgb, vec3(seen)), seen);
            }"""
    }
}
