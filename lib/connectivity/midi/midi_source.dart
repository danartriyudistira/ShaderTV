import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/services.dart';
import '../input_source.dart';
import 'midi_windows.dart' show listWindowsMidiDevices;

class MidiSource implements InputSource {
  static const _channel = MethodChannel('com.syntetika.shader_tv/midi');

  bool _running = false;
  bool _connected = false;
  String _deviceName = '';
  int _deviceId = -1;
  List<Map<String, dynamic>> _deviceList = [];
  String _lastError = '';
  void Function(String address, double value)? _onMessage;
  void Function(int channel, int note, int velocity)? onNoteOn;
  void Function(int channel, int note)? onNoteOff;

  @override
  String get name => _connected ? _deviceName : 'USB MIDI';

  @override
  bool get isRunning => _running;

  bool get isConnected => _connected;

  int get connectedDeviceId => _deviceId;

  List<Map<String, dynamic>> get deviceList => _deviceList;

  Future<List<Map<String, dynamic>>> listDevices() async {
    if (Platform.isWindows) {
      _deviceList = listWindowsMidiDevices();
      return _deviceList;
    }
    try {
      final result = await _channel.invokeMethod('listDevices');
      final map = result as Map<dynamic, dynamic>;
      final devicesList = map['devices'] as List<dynamic>;
      _deviceList = devicesList.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      _lastError = map['error'] as String? ?? '';
    } catch (e) {
      _deviceList = [];
      _lastError = 'Dart exception: $e';
    }
    return _deviceList;
  }

  String get lastError => _lastError;

  Future<bool> connectDevice(int deviceId, {int portIndex = 0}) async {
    try {
      await _disconnect();
      final device = await _channel.invokeMethod('connectDevice', {
        'deviceId': deviceId,
        'portIndex': portIndex,
      });
      if (device != null) {
        final map = Map<String, dynamic>.from(device as Map);
        _deviceName = map['name'] as String? ?? 'MIDI Device';
        _deviceId = deviceId;
        _connected = true;
        if (_running) _startListening();
        return true;
      }
    } catch (_) {}
    return false;
  }

  void _addDeviceToCache(Map<String, dynamic> device) {
    final id = device['id'];
    final exists = _deviceList.any((d) => d['id'] == id);
    if (!exists) {
      _deviceList = [..._deviceList, device];
    }
  }

  Future<void> _disconnect() async {
    _connected = false;
    _deviceName = '';
    _deviceId = -1;
    try {
      await _channel.invokeMethod('disconnect');
    } catch (_) {}
  }

  void _startListening() {
    _channel.setMethodCallHandler((call) {
      switch (call.method) {
        case 'onMidiEvent':
          _handleMidiEvent(call.arguments as Map<dynamic, dynamic>?);
        case 'onDeviceAttached':
          final d = call.arguments as Map<dynamic, dynamic>?;
          if (d != null) {
            _addDeviceToCache(Map<String, dynamic>.from(d));
            if (!_connected) {
              final id = d['id'] as int? ?? -1;
              connectDevice(id);
            }
          }
        case 'onDeviceDetached':
        case 'onDeviceDisconnected':
          _connected = false;
          _deviceName = '';
          _deviceId = -1;
          _deviceList = [];
      }
      return Future.value();
    });
  }

  final Map<int, int> _noteTimestamps = {};

  void _handleMidiEvent(Map<dynamic, dynamic>? msg) {
    if (msg == null || _onMessage == null) return;
    final type = msg['type'] as int? ?? 0;
    final data1 = msg['data1'] as int? ?? 0;
    final data2 = msg['data2'] as int? ?? 0;

    switch (type) {
      case 0xB0: // Control Change
        if (data1 >= 1 && data1 <= 4) {
          final v = data2 / 127.0;
          _onMessage!('/cc$data1', v);
          _onMessage!('/midi/cc$data1', v);
        }
        break;
      case 0x90: // Note On
        if (data2 > 0) {
          final pitch = data1 / 127.0;
          final vel = data2 / 127.0;
          _noteTimestamps[data1] = DateTime.now().millisecondsSinceEpoch;
          _onMessage!('/note/on', pitch);
          _onMessage!('/note/velocity', vel);
          onNoteOn?.call(msg['channel'] as int? ?? 0, data1, data2);
        } else {
          onNoteOff?.call(msg['channel'] as int? ?? 0, data1);
        }
        break;
      case 0x80: // Note Off
        _noteTimestamps.remove(data1);
        onNoteOff?.call(msg['channel'] as int? ?? 0, data1);
        break;
      case 0xF8: // MIDI Clock
        _onMessage!('/midi/clock', 0.0);
        break;
    }
  }

  @override
  Future<void> start(void Function(String address, double value) onMessage) async {
    _onMessage = onMessage;
    _running = true;
    _startListening();
    await listDevices();
    if (_connected) {
      // already connected
    } else if (_deviceList.isNotEmpty) {
      await connectDevice(_deviceList.first['id'] as int);
    }
  }

  @override
  Future<void> stop() async {
    _running = false;
    _onMessage = null;
    try {
      _channel.setMethodCallHandler(null);
    } catch (_) {}
  }

  // MIDI Output methods
  Future<void> sendNoteOn(int channel, int note, int velocity) async {
    try {
      await _channel.invokeMethod('sendNoteOn', {
        'channel': channel,
        'note': note,
        'velocity': velocity,
      });
    } catch (_) {}
  }

  Future<void> sendNoteOff(int channel, int note) async {
    try {
      await _channel.invokeMethod('sendNoteOff', {
        'channel': channel,
        'note': note,
      });
    } catch (_) {}
  }

  Future<void> sendCC(int channel, int cc, int value) async {
    try {
      await _channel.invokeMethod('sendCC', {
        'channel': channel,
        'cc': cc,
        'value': value,
      });
    } catch (_) {}
  }

  Future<void> sendProgramChange(int channel, int program) async {
    try {
      await _channel.invokeMethod('sendProgramChange', {
        'channel': channel,
        'program': program,
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    stop();
    _disconnect();
  }
}
