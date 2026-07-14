import 'package:flutter/services.dart';

class AudioEngine {
  static const _channel = MethodChannel('com.syntetika.shader_tv/audio');

  bool _started = false;

  bool get isStarted => _started;

  Future<void> start() async {
    try {
      await _channel.invokeMethod('start');
      _started = true;
    } catch (_) {}
  }

  Future<void> stop() async {
    try {
      await _channel.invokeMethod('stop');
    } catch (_) {}
    _started = false;
  }

  void noteOn(int channel, int note, int velocity) {
    _channel.invokeMethod('noteOn', {
      'channel': channel,
      'note': note,
      'velocity': velocity,
    });
  }

  void noteOff(int channel, int note) {
    _channel.invokeMethod('noteOff', {
      'channel': channel,
      'note': note,
    });
  }

  void setProgram(int program) {
    _channel.invokeMethod('setProgram', {'program': program});
  }

  Future<void> reset() async {
    try {
      await _channel.invokeMethod('reset');
    } catch (_) {}
  }

  void dispose() {
    stop();
  }
}
