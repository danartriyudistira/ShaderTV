import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../input_source.dart';
import 'osc_message.dart';

class OscSource implements InputSource {
  RawDatagramSocket? _socket;
  StreamSubscription<RawSocketEvent>? _subscription;
  final int port;
  bool _running = false;
  int _msgCount = 0;

  OscSource({required this.port});

  @override
  String get name => 'OSC';

  @override
  bool get isRunning => _running;

  int get listenerPort => _socket?.port ?? port;

  @override
  Future<void> start(void Function(String address, double value) onMessage) async {
    if (_running) return;
    try {
      _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, port);
      _running = true;
      debugPrint('OSC listening on port $port');
      _subscription = _socket!.listen((event) {
        if (event == RawSocketEvent.read) {
          final datagram = _socket!.receive();
          if (datagram != null && datagram.data.isNotEmpty) {
            _msgCount++;
            final msg = OscMessage.parse(datagram.data);
            if (msg != null) {
              if (_msgCount <= 5) {
                debugPrint('OSC recv: ${msg.address} = ${msg.value.toStringAsFixed(4)}');
              }
              onMessage(msg.address, msg.value);
            } else {
              if (_msgCount <= 5) {
                final preview = String.fromCharCodes(
                  datagram.data.take(32),
                ).replaceAll('\x00', '\\0');
                debugPrint('OSC unparsed [${datagram.data.length}B]: $preview');
              }
            }
          }
        }
      });
    } catch (e) {
      debugPrint('OSC bind failed: $e');
      _running = false;
    }
  }

  @override
  Future<void> stop() async {
    _running = false;
    await _subscription?.cancel();
    _socket?.close();
    _subscription = null;
    _socket = null;
  }

  @override
  void dispose() {
    stop();
  }
}
