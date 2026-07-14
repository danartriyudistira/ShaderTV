import 'dart:ui' as ui;

class ShaderLoader {
  final Map<String, ui.FragmentProgram> _cache = {};

  Future<ui.FragmentProgram> load(String assetPath) async {
    if (_cache.containsKey(assetPath)) return _cache[assetPath]!;
    final program = await ui.FragmentProgram.fromAsset(assetPath);
    _cache[assetPath] = program;
    return program;
  }

  void clear() => _cache.clear();
}
