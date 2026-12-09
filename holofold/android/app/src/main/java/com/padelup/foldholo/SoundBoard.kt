package com.padelup.foldholo

import android.content.res.AssetManager
import android.media.AudioAttributes
import android.media.SoundPool
import android.util.Log

/** Les sons de la version iOS (apparition, voix et pas des dinosaures), joués par SoundPool. */
class SoundBoard(assets: AssetManager) {
    private val pool = SoundPool.Builder()
        .setMaxStreams(4)
        .setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_GAME)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build(),
        )
        .build()
    private val sounds = HashMap<String, Int>()
    private val ready = HashSet<Int>()
    private var playing = 0

    init {
        pool.setOnLoadCompleteListener { _, id, status -> if (status == 0) ready += id }
        for (name in listOf("holo-rise", "holo-fall", "holo-fete", "trex-roar", "diplodocus-call", "dino-step")) {
            try {
                assets.openFd("$name.m4a").use { sounds[name] = pool.load(it, 1) }
            } catch (e: java.io.IOException) {
                Log.w("FoldHolo", "Son absent : $name", e)
            }
        }
    }

    /** `exclusive` : ce son coupe le précédent du même genre (l'apparition et le renvoi ne se superposent pas). */
    fun play(name: String, volume: Float = 1f, exclusive: Boolean = false) {
        val id = sounds[name] ?: return
        if (id !in ready) return
        if (exclusive) pool.stop(playing)
        val stream = pool.play(id, volume, volume, 1, 0, 1f)
        if (exclusive) playing = stream
    }

    fun release() = pool.release()
}
