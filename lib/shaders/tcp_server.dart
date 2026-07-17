import 'dart:async';
import 'dart:io';

typedef ShaderReceivedCallback = void Function(String name, String source);

class TcpServer {
  ServerSocket? _server;
  ShaderReceivedCallback? onShaderReceived;
  bool _running = false;
  bool get isRunning => _running;

  Future<void> start(int port, {ShaderReceivedCallback? onReceived}) async {
    if (_running) return;
    onShaderReceived = onReceived;
    _server = await ServerSocket.bind(InternetAddress.anyIPv4, port);
    _running = true;
    _server!.listen(_handleClient, onError: (e) => _running = false);
  }

  void _handleClient(Socket client) {
    final completer = Completer<String?>();
    final parts = <int>[];
    client.listen(
      (data) {
        parts.addAll(data);
        final endIndex = parts.indexOf(0);
        if (endIndex != -1) {
          final bodyStart = endIndex + 1;
          if (bodyStart < parts.length) {
            final source = String.fromCharCodes(parts.sublist(bodyStart));
            completer.complete(source);
          }
        }
      },
      onDone: () {
        if (!completer.isCompleted) completer.complete(null);
        client.close();
      },
      onError: (e) {
        if (!completer.isCompleted) completer.complete(null);
        client.close();
      },
    );
    completer.future.then((source) {
      if (source != null && source.isNotEmpty) {
        final lines = source.split('\n');
        final nameLine = lines.firstWhere(
          (l) => l.startsWith('// Name:'),
          orElse: () => '// Name: Untitled',
        );
        final name = nameLine.replaceAll('// Name:', '').trim();
        onShaderReceived?.call(name, source);
      }
    });
  }

  Future<void> stop() async {
    _running = false;
    await _server?.close();
    _server = null;
  }
}
