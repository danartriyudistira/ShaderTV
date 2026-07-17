import 'package:flutter/services.dart';

class MidiChannel {
  final MethodChannel channel;

  MidiChannel(this.channel);

  void sendNoteOn(int channel_, int note, int velocity) {
    try {
      channel.invokeMethod('sendNoteOn', {
        'channel': channel_,
        'note': note,
        'velocity': velocity,
      });
    } catch (_) {}
  }

  void sendNoteOff(int channel_, int note) {
    try {
      channel.invokeMethod('sendNoteOff', {
        'channel': channel_,
        'note': note,
      });
    } catch (_) {}
  }
}
