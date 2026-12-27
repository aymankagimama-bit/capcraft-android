package io.github.artcraftandroid.capcraft.ui.editor

import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.LruCache
import androidx.compose.runtime.mutableIntStateOf
import io.github.artcraftandroid.capcraft.core.filmstrip
import io.github.artcraftandroid.capcraft.core.still
import io.github.artcraftandroid.capcraft.core.waveform
import io.github.artcraftandroid.capcraft.engine.Threads
import io.github.artcraftandroid.capcraft.engine.toBitmap
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/**
 * The timeline's pictures and waveforms, made off the main thread and kept in memory. A miss starts
 * the work and returns null; [version] changes when anything arrives, so the timeline redraws.
 *
 * The timeline draws on every touch event and every frame of playback, so a miss must be cheap and
 * must never turn into a retry storm:
 * - one decode lane keeps filmstrips from starving the preview and the rest of the app;
 * - a newer strip/wave request for the same file cancels the obsolete work (trimming a clip asks
 *   for a fresh window each frame, and only the last one is useful);
 * - a failure is remembered for a few seconds and never bumps [version], so a file that cannot be
 *   read is not requested, decoded, failed and redrawn in an endless loop;
 * - [version] is bumped on the main thread, and bursts of results share one redraw.
 */
object Thumbs {
    val version = mutableIntStateOf(0)
    private val main = Handler(Looper.getMainLooper())
    private val scope = CoroutineScope(SupervisorJob() + Threads.timeline)
    private val published = AtomicBoolean(false)

    /** Thumbnails are a cache, not the project: keep them to a share of the heap on small phones. */
    private val stripBytes = (Runtime.getRuntime().maxMemory() / 16L)
        .toInt()
        .coerceIn(8 * 1024 * 1024, 48 * 1024 * 1024)
    private val strips = object : LruCache<String, Bitmap>(stripBytes) {
        override fun sizeOf(key: String, value: Bitmap) = value.byteCount
    }
    private val waves = object : LruCache<String, FloatArray>(256) {
        override fun sizeOf(key: String, value: FloatArray) = value.size * 4
    }

    /** Keys with a job queued or running, so the same picture is never made twice. */
    private val jobs = ConcurrentHashMap<String, Job>()
    /** The newest request per file: older strip/wave jobs for the same file are obsolete. */
    private val latestStrip = ConcurrentHashMap<String, String>()
    private val latestWave = ConcurrentHashMap<String, String>()
    /** Keys that failed recently, and when (uptime ms). */
    private val failures = ConcurrentHashMap<String, Long>()
    private const val RETRY_MS = 5_000L

    private val retry = Runnable { publish() }

    /** Coalesces a burst of finished thumbnails into one main-thread redraw. */
    private fun publish() {
        if (published.compareAndSet(false, true)) {
            main.post {
                published.set(false)
                version.intValue++
            }
        }
    }

    private fun isBlocked(key: String): Boolean {
        val at = failures[key] ?: return false
        if (SystemClock.uptimeMillis() - at >= RETRY_MS) {
            failures.remove(key, at)
            return false
        }
        return true
    }

    private fun rememberFailure(key: String) {
        val now = SystemClock.uptimeMillis()
        failures[key] = now
        if (failures.size > 192) {
            failures.entries.removeIf { now - it.value >= RETRY_MS }
        }
        // Try once more after the cooldown, in case the file was still being written.
        main.removeCallbacks(retry)
        main.postDelayed(retry, RETRY_MS + 50)
    }

    private fun forgetFailure(key: String) {
        failures.remove(key)
    }

    private fun <T> start(
        key: String,
        wanted: () -> Boolean = { true },
        work: suspend () -> T?,
        store: (T) -> Unit,
    ) {
        if (jobs.containsKey(key)) return
        val job = scope.launch(start = CoroutineStart.LAZY) {
            try {
                val value = work()
                if (value != null && isActive && wanted()) {
                    forgetFailure(key)
                    store(value)
                } else if (isActive && wanted()) {
                    rememberFailure(key)
                }
            } catch (_: kotlinx.coroutines.CancellationException) {
                // Replaced by a newer request for the same file, or the scope is going away.
            } catch (_: Throwable) {
                if (isActive && wanted()) rememberFailure(key)
            } finally {
                val self = kotlin.coroutines.coroutineContext[Job]
                if (self != null) jobs.remove(key, self)
            }
        }
        if (jobs.putIfAbsent(key, job) != null) {
            job.cancel()
            return
        }
        job.start()
    }

    private fun cancel(key: String) {
        jobs.remove(key)?.cancel()
    }

    /** A strip of [count] frames of [path] between two source times, [height] pixels tall. */
    fun strip(owner: String, path: String, fromUs: Long, toUs: Long, count: Int, height: Int): Bitmap? {
        val key = "s|$path|$fromUs|$toUs|$count|$height"
        strips.get(key)?.let { return it }
        if (isBlocked(key)) return null
        val slot = "$owner|$path"
        val previous = latestStrip.put(slot, key)
        if (previous != null && previous != key) cancel(previous)
        start(
            key,
            wanted = { latestStrip[slot] == key },
            work = {
                if (kotlin.coroutines.coroutineContext[Job]?.isActive != true || latestStrip[slot] != key) return@start null
                filmstrip(path, fromUs, toUs, count.toUInt(), height.toUInt()).toBitmap()
            },
            store = { bitmap ->
                if (latestStrip[slot] == key) {
                    strips.put(key, bitmap)
                    publish()
                }
            },
        )
        return null
    }

    /** A still (a photo, or a frame of a video at [atUs]) [width] pixels across. */
    fun still(path: String, atUs: Long, width: Int): Bitmap? {
        val key = "p|$path|$atUs|$width"
        strips.get(key)?.let { return it }
        if (isBlocked(key)) return null
        start(
            key,
            work = {
                if (kotlin.coroutines.coroutineContext[Job]?.isActive != true) return@start null
                still(path, atUs, width.toUInt()).toBitmap()
            },
            store = { bitmap ->
                strips.put(key, bitmap)
                publish()
            },
        )
        return null
    }

    /** [buckets] peaks of [path] between two source times, 0..1. */
    fun wave(owner: String, path: String, project: String, fromUs: Long, toUs: Long, buckets: Int): FloatArray? {
        val key = "w|$path|$project|$fromUs|$toUs|$buckets"
        waves.get(key)?.let { return it }
        if (isBlocked(key)) return null
        val slot = "$owner|$path"
        val previous = latestWave.put(slot, key)
        if (previous != null && previous != key) cancel(previous)
        start(
            key,
            wanted = { latestWave[slot] == key },
            work = {
                if (kotlin.coroutines.coroutineContext[Job]?.isActive != true || latestWave[slot] != key) return@start null
                waveform(path, project, fromUs, toUs, buckets.toUInt()).toFloatArray()
            },
            store = { peaks ->
                if (latestWave[slot] == key) {
                    waves.put(key, peaks)
                    publish()
                }
            },
        )
        return null
    }
}
