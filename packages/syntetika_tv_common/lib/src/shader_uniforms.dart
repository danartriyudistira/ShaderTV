import 'dart:typed_data';

class TriggerData {
  final double type;
  final double seed;
  final double pitch;
  final double velocity;
  final double age;
  const TriggerData(this.type, this.seed, this.pitch, this.velocity, this.age);
}

/// Builds uniform Float32List for Flutter FragmentShader.
///
/// Flutter FragmentShader.setFloat(index, value) maps uniforms in order
/// of declaration.
class Uniforms {
  static const int kMaxTriggers = 6;

  /// Build uniforms for the standard (non-ISF) default shader.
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
    final u = Float32List(43);
    u[0] = time;
    u[1] = width;
    u[2] = height;
    u[3] = 0.0; // u_bpm
    u[4] = cc1;
    u[5] = cc2;
    u[6] = cc3;
    u[7] = cc4;
    u[8] = cc5;
    u[9] = cc6;
    u[10] = cc7;
    u[11] = cc8;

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

  /// Build uniforms dynamically for ISF shaders.
  ///
  /// Scans the preprocessed GLSL source for `uniform float/int/vec2/vec3/vec4`
  /// declarations and fills values in declaration order.
  static Float32List buildIsf({
    required double time,
    required double width,
    required double height,
    required String glslSource,
    Map<String, double> inputValues = const {},
    double bpm = 0.0,
    List<TriggerData> triggers = const [],
  }) {
    final uniforms = <_UniformDef>[];

    // Parse uniform declarations from GLSL source
    final lines = glslSource.split('\n');
    for (final line in lines) {
      final trimmed = line.trim();
      if (!trimmed.startsWith('uniform ')) continue;
      if (trimmed.contains('sampler2D')) continue; // skip textures

      // Parse: uniform TYPE NAME;
      final match = RegExp(r'uniform\s+(\w+)\s+(\w+)').firstMatch(trimmed);
      if (match == null) continue;

      final type = match.group(1)!;
      final name = match.group(2)!;

      if (type == 'float' || type == 'int' || type == 'bool') {
        uniforms.add(_UniformDef(name, 'f'));
      } else if (type == 'vec2') {
        uniforms.add(_UniformDef(name, 'v2'));
      } else if (type == 'vec3') {
        uniforms.add(_UniformDef(name, 'v3'));
      } else if (type == 'vec4') {
        uniforms.add(_UniformDef(name, 'v4'));
      }
    }

    // Calculate total float slots needed
    int totalFloats = 0;
    for (final u in uniforms) {
      switch (u.type) {
        case 'f':
          totalFloats += 1;
          break;
        case 'v2':
          totalFloats += 2;
          break;
        case 'v3':
          totalFloats += 3;
          break;
        case 'v4':
          totalFloats += 4;
          break;
      }
    }

    if (totalFloats == 0) {
      // Fallback to standard layout
      return build(
        time: time,
        width: width,
        height: height,
        triggers: triggers,
      );
    }

    final u = Float32List(totalFloats);
    int idx = 0;

    for (final def in uniforms) {
      // Check if user provided a value for this uniform
      final userValue = inputValues[def.name];

      switch (def.name) {
        case 'u_time':
        case 'TIME':
          u[idx] = time;
          idx += 1;
          break;
        case 'u_resolution':
        case 'RENDERSIZE':
          u[idx] = width;
          u[idx + 1] = height;
          idx += 2;
          break;
        case 'u_timedelta':
        case 'TIMEDELTA':
          u[idx] = 1.0 / 60.0; // assume 60fps
          idx += 1;
          break;
        case 'u_passindex':
        case 'PASSINDEX':
          u[idx] = 0.0;
          idx += 1;
          break;
        case 'u_frameindex':
        case 'FRAMEINDEX':
          u[idx] = 0.0;
          idx += 1;
          break;
        case 'u_date':
        case 'DATE':
          final now = DateTime.now();
          u[idx] = now.year.toDouble();
          u[idx + 1] = now.month.toDouble();
          u[idx + 2] = now.day.toDouble();
          u[idx + 3] = (now.hour * 3600 + now.minute * 60 + now.second).toDouble();
          idx += 4;
          break;
        case 'u_bpm':
          u[idx] = bpm;
          idx += 1;
          break;
        default:
          if (userValue != null) {
            u[idx] = userValue;
            idx += 1;
            if (def.type == 'v2' || def.type == 'v3' || def.type == 'v4') {
              final extra = def.type == 'v2' ? 1 : (def.type == 'v3' ? 2 : 3);
              for (int j = 0; j < extra; j++) {
                u[idx + j] = 0.0;
              }
              idx += extra;
            }
          } else {
            // Default: zero
            final slots = def.type == 'v2' ? 2 : (def.type == 'v3' ? 3 : (def.type == 'v4' ? 4 : 1));
            for (int j = 0; j < slots; j++) {
              u[idx + j] = 0.0;
            }
            idx += slots;
          }
          break;
      }
    }

    return u;
  }
}

class _UniformDef {
  final String name;
  final String type; // f, v2, v3, v4
  const _UniformDef(this.name, this.type);
}
