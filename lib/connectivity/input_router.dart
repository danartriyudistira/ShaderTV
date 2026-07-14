import 'input_source.dart';
import 'osc/osc_source.dart';
import 'midi/midi_source.dart';

class InputRouter {
  final OscSource osc;
  final MidiSource midi;

  InputRouter({required int oscPort})
      : osc = OscSource(port: oscPort),
        midi = MidiSource();

  List<InputSource> get sources => [osc, midi];

  Future<void> startOsc(void Function(String address, double value) onMessage) {
    return osc.start(onMessage);
  }

  Future<void> startMidi(void Function(String address, double value) onMessage) {
    return midi.start(onMessage);
  }

  void stopAll() {
    osc.stop();
    midi.stop();
  }

  void dispose() {
    stopAll();
    osc.dispose();
    midi.dispose();
  }
}
