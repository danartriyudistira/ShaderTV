abstract class InputSource {
  String get name;
  bool get isRunning;
  Future<void> start(void Function(String address, double value) onMessage);
  Future<void> stop();
  void dispose();
}
