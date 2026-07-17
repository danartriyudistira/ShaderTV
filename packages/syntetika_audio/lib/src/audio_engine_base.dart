import 'package:flutter/services.dart';

class AudioEngineBase {
  final MethodChannel channel;
  bool _started = false;
  bool get isStarted => _started;

  AudioEngineBase(this.channel);

  Future<void> start() async {
    try {
      await channel.invokeMethod('start');
      _started = true;
    } catch (_) {}
  }

  Future<void> stop() async {
    try {
      await channel.invokeMethod('stop');
    } catch (_) {}
    _started = false;
  }
}
