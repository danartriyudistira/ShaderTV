import 'dart:ffi';
import 'package:ffi/ffi.dart';

final DynamicLibrary _winmm = DynamicLibrary.open('winmm.dll');

typedef _MidiInGetNumDevsNative = Uint32 Function();
typedef _MidiInGetNumDevsDart = int Function();

typedef _MidiInGetDevCapsWNative = Uint32 Function(Uint32, Pointer<MidiInCapsW>, Uint32);
typedef _MidiInGetDevCapsWDart = int Function(int, Pointer<MidiInCapsW>, int);

final _midiInGetNumDevs = _winmm
    .lookupFunction<_MidiInGetNumDevsNative, _MidiInGetNumDevsDart>('midiInGetNumDevs');

final _midiInGetDevCapsW = _winmm
    .lookupFunction<_MidiInGetDevCapsWNative, _MidiInGetDevCapsWDart>('midiInGetDevCapsW');

final class MidiInCapsW extends Struct {
  @Uint16()
  external int wMid;

  @Uint16()
  external int wPid;

  @Uint32()
  external int vDriverVersion;

  @Array(32)
  external Array<Uint16> szPname;

  @Uint32()
  external int dwSupport;
}

String _readName(Pointer<MidiInCapsW> caps) {
  final units = <int>[];
  for (int i = 0; i < 32; i++) {
    final unit = caps.ref.szPname[i];
    if (unit == 0) break;
    units.add(unit);
  }
  return String.fromCharCodes(units);
}

List<Map<String, dynamic>> listWindowsMidiDevices() {
  final devices = <Map<String, dynamic>>[];
  final count = _midiInGetNumDevs();
  for (int i = 0; i < count; i++) {
    final caps = calloc<MidiInCapsW>();
    try {
      final result = _midiInGetDevCapsW(i, caps, sizeOf<MidiInCapsW>());
      if (result == 0) {
        final name = _readName(caps);
        devices.add({
          'id': i,
          'name': name,
          'manufacturer': '',
          'productName': name,
          'vendorId': caps.ref.wMid,
          'productId': caps.ref.wPid,
        });
      }
    } finally {
      calloc.free(caps);
    }
  }
  return devices;
}
