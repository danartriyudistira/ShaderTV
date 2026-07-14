import 'dart:typed_data';

class TriggerData {
  final double type;
  final double seed;
  final double pitch;
  final double velocity;
  final double age;
  const TriggerData(this.type, this.seed, this.pitch, this.velocity, this.age);
}

class Uniforms {
  static const int count = 111;

  static const int kMaxTriggers = 6;

  static Float32List build({
    required double time,
    required double width,
    required double height,
    double cc1 = 0.5,
    double cc2 = 0.5,
    double cc3 = 0.4,
    double cc4 = 0.24,
    double cc5 = 0.0,
    double cc6 = 0.0,
    double cc7 = 0.0,
    double cc8 = 0.0,
    List<TriggerData> triggers = const [],
  }) {
    final u = Float32List(count);
    u[0] = time;
    u[1] = width;
    u[2] = height;
    u[3] = 0.0; // bpm (reserved)
    u[4] = cc1; // intensity
    u[5] = cc2; // decay
    u[6] = cc3; // scale/spread
    u[7] = cc4; // chaos
    u[8] = cc5; // invert + flicker speed
    u[9] = cc6; // rgb shift + glitch + speed
    u[10] = cc7; // mirror variable
    u[11] = cc8; // combined color effects

    final n = triggers.length > kMaxTriggers ? kMaxTriggers : triggers.length;
    u[12] = n.toDouble();

    for (int i = 0; i < n; i++) {
      final t = triggers[i];
      u[13 + i] = t.type;
      u[19 + i] = t.seed;
      u[25 + i] = t.pitch;
      u[31 + i] = t.velocity;
      u[37 + i] = t.age;
    }
    return u;
  }
}
