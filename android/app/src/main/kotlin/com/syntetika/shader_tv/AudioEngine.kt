package com.syntetika.shader_tv

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.util.Log
import kotlin.math.*

enum class Waveform { SAW, SQUARE, TRIANGLE, SINE, PULSE }

data class SynthPreset(
    val wave: Waveform,
    val pulseWidth: Double = 0.5,
    val filterCutoff: Double = 1200.0,
    val attackMs: Int = 5,
    val decayMs: Int = 300,
    val releaseMs: Int = 800,
)

private val presets = listOf(
    SynthPreset(Waveform.SAW, filterCutoff = 1200.0, attackMs = 5, decayMs = 300, releaseMs = 800),
    SynthPreset(Waveform.SQUARE, filterCutoff = 800.0, attackMs = 5, decayMs = 400, releaseMs = 600),
    SynthPreset(Waveform.TRIANGLE, filterCutoff = 600.0, attackMs = 10, decayMs = 500, releaseMs = 800),
    SynthPreset(Waveform.SINE, filterCutoff = 400.0, attackMs = 50, decayMs = 600, releaseMs = 1200),
    SynthPreset(Waveform.SAW, pulseWidth = 0.0, filterCutoff = 300.0, attackMs = 5, decayMs = 200, releaseMs = 400),
    SynthPreset(Waveform.SQUARE, filterCutoff = 2000.0, attackMs = 2, decayMs = 200, releaseMs = 300),
    SynthPreset(Waveform.SAW, filterCutoff = 1500.0, attackMs = 1, decayMs = 150, releaseMs = 200),
    SynthPreset(Waveform.SQUARE, filterCutoff = 800.0, attackMs = 5, decayMs = 800, releaseMs = 600),
    SynthPreset(Waveform.SINE, filterCutoff = 2000.0, attackMs = 1, decayMs = 1000, releaseMs = 1500),
    SynthPreset(Waveform.PULSE, pulseWidth = 0.25, filterCutoff = 1000.0, attackMs = 5, decayMs = 300, releaseMs = 600),
    SynthPreset(Waveform.PULSE, pulseWidth = 0.12, filterCutoff = 1200.0, attackMs = 1, decayMs = 800, releaseMs = 1500),
)

private const val MAX_VOICES = 4

private class Voice {
    var active = false
    var note = 0
    var velocity = 0f
    var envState = 0 // 0=idle, 1=attack, 2=decay, 3=release
    var phase = 0.0
    var envelope = 0.0
    var filterOut = 0.0
    var adsrCounter = 0
    var lastTimestamp = 0L

    fun reset() {
        active = false
        note = 0
        velocity = 0f
        envState = 0
        phase = 0.0
        envelope = 0.0
        filterOut = 0.0
        adsrCounter = 0
    }
}

class AudioEngine(private val context: Context) {

    companion object {
        private const val TAG = "AudioEngine"
    }

    @Volatile private var audioTrack: AudioTrack? = null
    @Volatile private var running = false
    private var audioThread: Thread? = null

    private val sampleRate = 44100
    private val bufferSize = 512

    // Audio Focus
    private val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private var audioFocusRequest: AudioFocusRequest? = null
    @Volatile private var hasAudioFocus = false

    // Current preset
    @Volatile private var program = 0
    private val preset get() = presets[program.coerceIn(0, presets.size - 1)]

    // 4-voice polyphonic synth
    private val voices = Array(MAX_VOICES) { Voice() }

    private var attackSamples = 0
    private var decaySamples = 0
    private var releaseSamples = 0

    private val audioFocusListener = AudioManager.OnAudioFocusChangeListener { focusChange ->
        when (focusChange) {
            AudioManager.AUDIOFOCUS_GAIN -> {
                Log.d(TAG, "Audio focus gained")
                hasAudioFocus = true
                audioTrack?.play()
            }
            AudioManager.AUDIOFOCUS_LOSS,
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> {
                Log.d(TAG, "Audio focus lost: $focusChange")
                hasAudioFocus = false
                audioTrack?.pause()
            }
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK -> {
                Log.d(TAG, "Audio focus loss transient can duck")
            }
        }
    }

    fun setProgram(pg: Int) {
        program = pg.coerceIn(0, presets.size - 1)
        val p = preset
        attackSamples = (sampleRate * p.attackMs / 1000f).toInt().coerceAtLeast(1)
        decaySamples = (sampleRate * p.decayMs / 1000f).toInt().coerceAtLeast(1)
        releaseSamples = (sampleRate * p.releaseMs / 1000f).toInt().coerceAtLeast(1)
    }

    private fun requestAudioFocus(): Boolean {
        val focusRequest = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_GAME)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build()
            )
            .setOnAudioFocusChangeListener(audioFocusListener)
            .setAcceptsDelayedFocusGain(true)
            .build()

        val result = audioManager.requestAudioFocus(focusRequest)
        audioFocusRequest = focusRequest
        hasAudioFocus = (result == AudioManager.AUDIOFOCUS_REQUEST_GRANTED)
        Log.d(TAG, "requestAudioFocus: result=$result, hasFocus=$hasAudioFocus")
        return hasAudioFocus
    }

    private fun abandonAudioFocus() {
        audioFocusRequest?.let {
            audioManager.abandonAudioFocusRequest(it)
            Log.d(TAG, "abandonAudioFocus")
        }
        hasAudioFocus = false
        audioFocusRequest = null
    }

    fun start() {
        if (running) {
            Log.d(TAG, "start: already running")
            return
        }

        if (!requestAudioFocus()) {
            Log.w(TAG, "start: could not get audio focus, trying anyway")
        }

        Log.d(TAG, "start: creating AudioTrack")
        setProgram(program)

        val bufferSizeMin = AudioTrack.getMinBufferSize(
            sampleRate,
            AudioFormat.CHANNEL_OUT_MONO,
            AudioFormat.ENCODING_PCM_FLOAT
        )

        audioTrack = AudioTrack.Builder()
            .setAudioAttributes(AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_GAME)
                .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                .build())
            .setAudioFormat(AudioFormat.Builder()
                .setEncoding(AudioFormat.ENCODING_PCM_FLOAT)
                .setSampleRate(sampleRate)
                .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                .build())
            .setTransferMode(AudioTrack.MODE_STREAM)
            .setBufferSizeInBytes(bufferSize.coerceAtLeast(bufferSizeMin) * 4)
            .build()

        audioTrack?.play()
        running = true

        audioThread = Thread {
            val buffer = FloatArray(bufferSize)
            while (running) {
                try {
                    if (audioTrack == null) {
                        Log.d(TAG, "thread: recreating AudioTrack")
                        val minSize = AudioTrack.getMinBufferSize(
                            sampleRate,
                            AudioFormat.CHANNEL_OUT_MONO,
                            AudioFormat.ENCODING_PCM_FLOAT
                        )
                        val newTrack = AudioTrack.Builder()
                            .setAudioAttributes(AudioAttributes.Builder()
                                .setUsage(AudioAttributes.USAGE_GAME)
                                .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                                .build())
                            .setAudioFormat(AudioFormat.Builder()
                                .setEncoding(AudioFormat.ENCODING_PCM_FLOAT)
                                .setSampleRate(sampleRate)
                                .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                                .build())
                            .setTransferMode(AudioTrack.MODE_STREAM)
                            .setBufferSizeInBytes(minSize.coerceAtLeast(bufferSize) * 4)
                            .build()
                        newTrack.play()
                        audioTrack = newTrack
                    }

                    val p = preset
                    val cutoff = p.filterCutoff

                    for (i in 0 until bufferSize) {
                        var sample = 0.0

                        // Mix all 4 voices
                        for (v in 0 until MAX_VOICES) {
                            val voice = voices[v]
                            if (!voice.active || voice.envState == 0) continue

                            val freq = midiToFreq(voice.note)
                            voice.phase += freq / sampleRate
                            if (voice.phase >= 1.0) voice.phase -= 1.0

                            val raw: Double = when (p.wave) {
                                Waveform.SAW -> voice.phase * 2.0 - 1.0
                                Waveform.SQUARE -> if (voice.phase < 0.5) 1.0 else -1.0
                                Waveform.TRIANGLE -> abs(voice.phase * 4.0 - 2.0) - 1.0
                                Waveform.SINE -> sin(voice.phase * 2.0 * PI)
                                Waveform.PULSE -> if (voice.phase < p.pulseWidth) 1.0 else -1.0
                            }

                            var wave = raw * voice.velocity
                            wave = wave - wave * wave * wave * 0.3

                            voice.filterOut += (wave - voice.filterOut) * cutoff / sampleRate
                            voice.filterOut = max(-1.0, min(1.0, voice.filterOut))

                            when (voice.envState) {
                                1 -> {
                                    voice.envelope += 1.0 / attackSamples
                                    if (++voice.adsrCounter >= attackSamples) {
                                        voice.adsrCounter = 0
                                        voice.envState = 2
                                    }
                                }
                                2 -> {
                                    voice.envelope -= 1.0 / decaySamples
                                    if (voice.envelope <= 0.0) {
                                        voice.envelope = 0.0
                                        voice.envState = 0
                                        voice.active = false
                                    }
                                }
                                3 -> {
                                    voice.envelope -= 1.0 / releaseSamples
                                    if (voice.envelope <= 0.0) {
                                        voice.envelope = 0.0
                                        voice.envState = 0
                                        voice.active = false
                                    }
                                }
                            }

                            sample += voice.filterOut * voice.envelope * 0.25
                        }

                        buffer[i] = sample.coerceIn(-1.0, 1.0).toFloat()
                    }
                    audioTrack?.write(buffer, 0, bufferSize, AudioTrack.WRITE_BLOCKING)
                } catch (e: Exception) {
                    Log.e(TAG, "thread: write error: ${e.message}", e)
                    try { audioTrack?.stop() } catch (_: Exception) {}
                    try { audioTrack?.release() } catch (_: Exception) {}
                    audioTrack = null
                    try { Thread.sleep(100) } catch (_: Exception) {}
                }
            }
        }
        audioThread?.start()
    }

    fun noteOn(channel: Int, note: Int, velocity: Int) {
        if (!running) {
            Log.w(TAG, "noteOn: not running, dropping note=$note")
            return
        }
        Log.d(TAG, "noteOn: note=$note velocity=$velocity")

        val now = System.currentTimeMillis()

        // Try to find an inactive voice first
        var targetVoice: Voice? = null
        for (v in 0 until MAX_VOICES) {
            if (!voices[v].active || voices[v].envState == 0) {
                targetVoice = voices[v]
                break
            }
        }

        // If all voices active, steal the oldest one (voice stealing)
        if (targetVoice == null) {
            var oldestTime = Long.MAX_VALUE
            for (v in 0 until MAX_VOICES) {
                if (voices[v].lastTimestamp < oldestTime) {
                    oldestTime = voices[v].lastTimestamp
                    targetVoice = voices[v]
                }
            }
        }

        targetVoice?.let { voice ->
            voice.reset()
            voice.active = true
            voice.note = note
            voice.velocity = velocity / 127f
            voice.envState = 1
            voice.lastTimestamp = now
        }
    }

    fun noteOff(channel: Int, note: Int) {
        if (!running) return
        Log.d(TAG, "noteOff: note=$note")

        // Find the voice playing this note and trigger release
        for (v in 0 until MAX_VOICES) {
            if (voices[v].active && voices[v].note == note && voices[v].envState in 1..2) {
                voices[v].envState = 3
            }
        }
    }

    fun stop() {
        Log.d(TAG, "stop: running=$running")
        running = false
        audioThread?.join(1000)
        try { audioTrack?.stop() } catch (_: Exception) {}
        try { audioTrack?.release() } catch (_: Exception) {}
        audioTrack = null
        for (v in 0 until MAX_VOICES) {
            voices[v].reset()
        }
        abandonAudioFocus()
        Log.d(TAG, "stop: done")
    }

    private fun midiToFreq(note: Int): Double {
        return 440.0 * 2.0.pow((note - 69) / 12.0)
    }
}
