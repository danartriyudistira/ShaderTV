import 'dart:async';
import 'dart:math';

class RandomNoteGenerator {
  // C, Db, Eb, G, Ab scale across octaves
  static const List<List<int>> _pitchSets = [
    [48, 49, 51, 55, 56],  // C3, Db3, Eb3, G3, Ab3
    [60, 61, 63, 67, 68],  // C4, Db4, Eb4, G4, Ab4
    [72, 73, 75, 79, 80],  // C5, Db5, Eb5, G5, Ab5
    [48, 60, 61, 67, 68],  // Mixed: C3, C4, Db4, G4, Ab4
    [49, 55, 60, 63, 72],  // Mixed: Db3, G3, C4, Eb4, C5
  ];

  final Random _random = Random();
  List<int> _sequence = [];
  int _noteIndex = 0;
  int _loopCount = 0;
  Timer? _timer;
  bool _enabled = false;
  double _bpm = 120;
  int _noteDivider = 1;

  void Function(int pitch, int velocity)? onNote;
  void Function(int pitch)? onNoteOff;

  bool get enabled => _enabled;

  void setBpm(double bpm) {
    final clamped = bpm.clamp(40.0, 240.0).toDouble();
    if (clamped == _bpm) return;
    _bpm = clamped;
    if (_enabled) {
      _stop();
      _start();
    }
  }

  void setNoteDivider(int divider) {
    final clamped = divider.clamp(1, 8);
    if (clamped == _noteDivider) return;
    _noteDivider = clamped;
    if (_enabled) {
      _stop();
      _start();
    }
  }

  void start() {
    if (_enabled) return;
    _enabled = true;
    _generate();
    _start();
  }

  void stop() {
    _enabled = false;
    _stop();
    _sequence = [];
    _noteIndex = 0;
    _loopCount = 0;
  }

  void _start() {
    final interval = Duration(
      milliseconds: (60000.0 / _bpm / _noteDivider).round().clamp(10, 5000),
    );
    _timer = Timer.periodic(interval, (_) => _tick());
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  void _generate() {
    final setIndex = _random.nextInt(_pitchSets.length);
    final pitches = List<int>.from(_pitchSets[setIndex]);
    pitches.shuffle(_random);
    _sequence = pitches;
    _noteIndex = 0;
    _loopCount = 0;
  }

  void _tick() {
    if (_sequence.isEmpty) return;
    if (_noteIndex >= _sequence.length) {
      _noteIndex = 0;
      _loopCount++;
      if (_loopCount >= 8) {
        _generate();
      } else {
        _sequence.shuffle(_random);
        _noteIndex = 0;
      }
    }
    if (_noteIndex < _sequence.length) {
      final pitch = _sequence[_noteIndex];
      final velocity = 60 + _random.nextInt(68);
      onNote?.call(pitch, velocity);
      Future.delayed(const Duration(milliseconds: 50), () {
        onNoteOff?.call(pitch);
      });
      _noteIndex++;
    }
  }
}
