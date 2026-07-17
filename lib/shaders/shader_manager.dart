import 'dart:io';
import 'dart:ui' as ui;
import 'package:path_provider/path_provider.dart';
import 'package:syntetika_tv_common/syntetika_tv_common.dart';

class ShaderSlot {
  final String name;
  final String assetPath;
  ShaderSlot(this.name, this.assetPath);
}

class ShaderManager {
  final ShaderLoader _loader = ShaderLoader();
  ui.FragmentProgram? _currentProgram;
  int _currentIndex = 0;

  final List<ShaderSlot> slots = [
    ShaderSlot('Default', 'assets/shaders/default.frag'),
  ];

  ui.FragmentProgram? get program => _currentProgram;
  int get currentIndex => _currentIndex;
  ShaderSlot get currentSlot => slots[_currentIndex];
  String get currentName => slots[_currentIndex].name;

  Future<void> load(int index) async {
    if (index < 0 || index >= slots.length) return;
    _currentIndex = index;
    _currentProgram = await _loader.load(slots[index].assetPath);
  }

  Future<void> reload() async {
    _loader.clear();
    await load(_currentIndex);
  }

  Future<int> addCustomShader(String name, String source) async {
    final dir = await getApplicationDocumentsDirectory();
    final shaderDir = Directory('${dir.path}/shaders');
    await shaderDir.create(recursive: true);
    final file = File('${shaderDir.path}/$name.frag');
    await file.writeAsString(source);
    slots.add(ShaderSlot(name, file.path));
    return slots.length - 1;
  }

  List<String> get slotNames => slots.map((s) => s.name).toList();

  void clear() => _loader.clear();
}
