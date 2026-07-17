import 'package:flutter/services.dart';
import 'package:syntetika_audio/syntetika_audio.dart';

class AudioEngine extends AudioEngineBase {
  AudioEngine() : super(const MethodChannel('com.syntetika.shader_tv/audio'));

  void noteOn(int ch, int note, int velocity) {
    channel.invokeMethod('noteOn', {
      'channel': ch,
      'note': note,
      'velocity': velocity,
    });
  }

  void noteOff(int ch, int note) {
    channel.invokeMethod('noteOff', {
      'channel': ch,
      'note': note,
    });
  }

  void setProgram(int program) {
    channel.invokeMethod('setProgram', {'program': program});
  }

  Future<void> reset() async {
    try {
      await channel.invokeMethod('reset');
    } catch (_) {}
  }

  void dispose() {
    stop();
  }
}
