import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class OscSocket {
  RawDatagramSocket? _socket;

  Future<void> bind() async {
    _socket ??= await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  }

  void send(String address, List<double> args, String host, int port) {
    if (_socket == null) return;
    try {
      _socket!.send(_encode(address, args), InternetAddress(host), port);
    } catch (_) {}
  }

  Uint8List _encode(String address, List<double> args) {
    final bytes = BytesBuilder();
    bytes.add(_paddedString(address));
    final tags = ',${(List.filled(args.length, 'f')).join()}';
    bytes.add(_paddedString(tags));
    for (final a in args) {
      final bd = ByteData(4)..setFloat32(0, a);
      bytes.add(bd.buffer.asUint8List());
    }
    return bytes.toBytes();
  }

  Uint8List _paddedString(String s) {
    final chars = ascii.encode(s);
    final pad = (4 - chars.length % 4) % 4;
    final out = Uint8List(chars.length + pad);
    out.setAll(0, chars);
    return out;
  }

  void close() {
    _socket?.close();
    _socket = null;
  }
}
