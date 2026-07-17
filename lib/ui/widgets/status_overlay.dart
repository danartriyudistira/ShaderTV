import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../connectivity/midi/midi_source.dart';
import '../../state/slider_state.dart';

const _instrumentNames = [
  'Saw Lead',
  'Square',
  'Triangle',
  'Sine Pad',
  'Bass',
  'Brass',
  'Keys',
  'Organ',
  'Bell',
  'Pulse',
  'Gamelan',
];

String _noteDividerLabel(int div) {
  switch (div) {
    case 1: return '1/4';
    case 2: return '1/8';
    case 4: return '1/16';
    case 8: return '1/32';
    default: return '1/4';
  }
}

class StatusOverlay extends ConsumerStatefulWidget {
  final Future<List<Map<String, dynamic>>> Function() onListDevices;
  final Future<bool> Function(int deviceId) onConnectDevice;
  final MidiSource? midiSource;
  final VoidCallback? onCloseOverlay;
  final void Function(int program)? onSetProgram;
  final List<String> shaderNames;
  final int currentShaderIndex;
  final void Function(int index)? onSwitchShader;

  const StatusOverlay({
    super.key,
    required this.onListDevices,
    required this.onConnectDevice,
    this.midiSource,
    this.onCloseOverlay,
    this.onSetProgram,
    this.shaderNames = const ['Default'],
    this.currentShaderIndex = 0,
    this.onSwitchShader,
  });

  @override
  StatusOverlayState createState() => StatusOverlayState();
}

class StatusOverlayState extends ConsumerState<StatusOverlay> {
  bool expanded = false;
  List<Map<String, dynamic>>? devices;
  bool loading = false;
  bool _toggling = false;
  String _diagnosticError = '';

  // Collapsed view focus index (0-8)
  int _focusIndex = 0;

  // Expanded view state - only MIDI DEVICE list
  int _deviceItemIndex = 0;

  int _getDeviceCount() => devices?.length ?? 0;

  Future<void> toggleDeviceList() async {
    if (_toggling) return;
    _toggling = true;

    if (expanded) {
      setState(() { expanded = false; _toggling = false; });
      return;
    }

    setState(() => loading = true);
    try {
      final d = await widget.onListDevices();
      if (!mounted) return;
      setState(() {
        devices = d;
        expanded = true;
        _deviceItemIndex = 0;
        loading = false;
        _toggling = false;
        _diagnosticError = widget.midiSource?.lastError ?? '';
      });
    } catch (_) {
      if (mounted) setState(() { loading = false; _toggling = false; _diagnosticError = 'Exception in listDevices'; });
    }
  }

  void closeDeviceList() {
    setState(() => expanded = false);
  }

  Future<void> connect(int deviceId) async {
    setState(() => loading = true);
    try {
      await widget.onConnectDevice(deviceId);
    } catch (_) {}
    if (!mounted) return;
    setState(() => loading = false);
    Future.delayed(const Duration(milliseconds: 500), () {
      if (mounted) closeDeviceList();
    });
  }

  void _toggleRndGen() {
    final cur = ref.read(randomGenEnabledProvider);
    ref.read(randomGenEnabledProvider.notifier).state = !cur;
    closeDeviceList();
  }

  void _changeMidiChIn(int delta) {
    final ch = ref.read(midiChannelProvider);
    int next = ch + delta;
    if (next < -1) next = 15;
    if (next > 15) next = -1;
    ref.read(midiChannelProvider.notifier).state = next;
  }

  void _changeMidiChOut(int delta) {
    final ch = ref.read(midiOutChannelProvider);
    int next = ch + delta;
    if (next < -1) next = 15;
    if (next > 15) next = -1;
    ref.read(midiOutChannelProvider.notifier).state = next;
  }

  void _changeInstr(int delta) {
    final pg = ref.read(midiProgramProvider);
    int next = pg + delta;
    if (next < 0) next = _instrumentNames.length - 1;
    if (next >= _instrumentNames.length) next = 0;
    ref.read(midiProgramProvider.notifier).state = next;
  }

  void _changeBpm(int delta) {
    final bpm = ref.read(bpmProvider);
    final next = bpm > 0 ? (bpm + delta * 5.0) : 120.0;
    ref.read(bpmProvider.notifier).state = next.clamp(40.0, 240.0);
  }

  void _changeNoteDivider(int delta) {
    final cur = ref.read(noteDividerProvider);
    final values = [1, 2, 4, 8];
    final idx = values.indexOf(cur);
    int next = idx + delta;
    if (next < 0) next = values.length - 1;
    if (next >= values.length) next = 0;
    ref.read(noteDividerProvider.notifier).state = values[next];
  }

  void _switchShader(int delta) {
    final names = widget.shaderNames;
    final cur = widget.currentShaderIndex;
    int next = cur + delta;
    if (next < 0) next = names.length - 1;
    if (next >= names.length) next = 0;
    widget.onSwitchShader?.call(next);
  }

  KeyEventResult handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    // Expanded mode - MIDI DEVICE list navigation only
    if (expanded && devices != null) {
      switch (event.logicalKey) {
        case LogicalKeyboardKey.arrowUp:
          if (_getDeviceCount() > 0) {
            setState(() => _deviceItemIndex = (_deviceItemIndex - 1 + _getDeviceCount()) % _getDeviceCount());
          }
          return KeyEventResult.handled;
        case LogicalKeyboardKey.arrowDown:
          if (_getDeviceCount() > 0) {
            setState(() => _deviceItemIndex = (_deviceItemIndex + 1) % _getDeviceCount());
          }
          return KeyEventResult.handled;
        case LogicalKeyboardKey.enter:
        case LogicalKeyboardKey.select:
          if (_deviceItemIndex < _getDeviceCount()) {
            final id = devices![_deviceItemIndex]['id'] as int?;
            if (id != null) connect(id);
          }
          return KeyEventResult.handled;
        case LogicalKeyboardKey.escape:
        case LogicalKeyboardKey.goBack:
          closeDeviceList();
          return KeyEventResult.ignored;
        default:
          break;
      }
    }

    // Collapsed mode - main menu navigation (0-8)
    if (!expanded) {
      switch (event.logicalKey) {
        case LogicalKeyboardKey.arrowUp:
          setState(() => _focusIndex = _focusIndex > 0 ? _focusIndex - 1 : 8);
          return KeyEventResult.handled;
        case LogicalKeyboardKey.arrowDown:
          setState(() => _focusIndex = _focusIndex < 8 ? _focusIndex + 1 : 0);
          return KeyEventResult.handled;
        case LogicalKeyboardKey.arrowLeft:
          if (_focusIndex == 1) {
            _switchShader(-1);
          } else if (_focusIndex == 3) {
            _changeMidiChIn(-1);
          } else if (_focusIndex == 4) {
            _changeMidiChOut(-1);
          } else if (_focusIndex == 5) {
            _changeInstr(-1);
          } else if (_focusIndex == 6) {
            _changeBpm(-1);
          } else if (_focusIndex == 7) {
            _changeNoteDivider(-1);
          }
          return KeyEventResult.handled;
        case LogicalKeyboardKey.arrowRight:
          if (_focusIndex == 1) {
            _switchShader(1);
          } else if (_focusIndex == 3) {
            _changeMidiChIn(1);
          } else if (_focusIndex == 4) {
            _changeMidiChOut(1);
          } else if (_focusIndex == 5) {
            _changeInstr(1);
          } else if (_focusIndex == 6) {
            _changeBpm(1);
          } else if (_focusIndex == 7) {
            _changeNoteDivider(1);
          }
          return KeyEventResult.handled;
        case LogicalKeyboardKey.enter:
        case LogicalKeyboardKey.select:
        case LogicalKeyboardKey.space:
          if (_focusIndex == 0) {
            _toggleRndGen();
          } else if (_focusIndex == 2) {
            toggleDeviceList();
          } else if (_focusIndex == 8) {
            widget.onCloseOverlay?.call();
          }
          return KeyEventResult.handled;
        default:
          break;
      }
    }

    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final oscListening = ref.watch(oscListeningProvider);
    final oscIp = ref.watch(oscIpProvider);
    final oscPort = ref.watch(oscPortProvider);
    final lastOscRx = ref.watch(oscLastReceivedProvider);
    final midiConnected = ref.watch(midiConnectedProvider);
    final midiDeviceName = ref.watch(midiDeviceNameProvider);
    final midiDeviceId = ref.watch(midiDeviceIdProvider);
    final lastMidiRx = ref.watch(midiLastReceivedProvider);
    final midiCh = ref.watch(midiChannelProvider);
    final midiPg = ref.watch(midiProgramProvider);
    final cc1 = ref.watch(cc1Provider);
    final cc2 = ref.watch(cc2Provider);
    final cc3 = ref.watch(cc3Provider);
    final cc4 = ref.watch(cc4Provider);
    final cc5 = ref.watch(cc5Provider);
    final cc6 = ref.watch(cc6Provider);
    final cc7 = ref.watch(cc7Provider);
    final cc8 = ref.watch(cc8Provider);
    final rndGenOn = ref.watch(randomGenEnabledProvider);
    final midiOutCh = ref.watch(midiOutChannelProvider);

    final oscActive = lastOscRx != null &&
        DateTime.now().difference(lastOscRx).inMilliseconds < 1500;
    final midiActive = lastMidiRx != null &&
        DateTime.now().difference(lastMidiRx).inMilliseconds < 1500;

    final menuOpen = expanded && devices != null;

    Color focusColor(int idx) =>
        !expanded && _focusIndex == idx ? Colors.cyan : Colors.white38;

    Widget buildRow({
      required String label,
      required String value,
      required int focusIdx,
      required VoidCallback onTap,
      bool selected = false,
    }) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: !expanded && _focusIndex == focusIdx
                ? Colors.cyan.withValues(alpha: 0.25)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
          ),
          padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '◀',
                style: TextStyle(
                  color: focusColor(focusIdx),
                  fontSize: 13,
                  fontFamily: 'monospace',
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 110,
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 13,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '▶',
                style: TextStyle(
                  color: focusColor(focusIdx),
                  fontSize: 13,
                  fontFamily: 'monospace',
                ),
              ),
              if (selected)
                const Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Icon(Icons.check_circle, color: Colors.green, size: 12),
                ),
            ],
          ),
        ),
      );
    }

    return Positioned(
      left: 16,
      bottom: 16,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: menuOpen ? Colors.cyan.withValues(alpha: 0.6) : Colors.white12,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // OSC row
            _StatusRow(
              label: 'OSC  $oscIp:$oscPort',
              active: oscListening,
              rxActive: oscActive,
            ),
            // 0: RND GEN (focus 0)
            GestureDetector(
              onTap: _toggleRndGen,
              child: Container(
                decoration: BoxDecoration(
                  color: !expanded && _focusIndex == 0
                      ? Colors.cyan.withValues(alpha: 0.25)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
                ),
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: rndGenOn ? Colors.green : Colors.white24,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'RND GEN',
                      style: TextStyle(
                        color: Colors.white54,
                        fontSize: 13,
                        fontFamily: 'monospace',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      rndGenOn ? 'ON' : 'OFF',
                      style: TextStyle(
                        color: rndGenOn ? Colors.greenAccent : Colors.white38,
                        fontSize: 13,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // 1: SHADER (focus 1)
            GestureDetector(
              onTap: () {},
              child: Container(
                decoration: BoxDecoration(
                  color: !expanded && _focusIndex == 1
                      ? Colors.cyan.withValues(alpha: 0.25)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
                ),
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.auto_awesome, color: Colors.white54, size: 14),
                    const SizedBox(width: 8),
                    const Text(
                      'SHADER',
                      style: TextStyle(
                        color: Colors.white54,
                        fontSize: 13,
                        fontFamily: 'monospace',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      widget.currentShaderIndex >= 0 && widget.currentShaderIndex < widget.shaderNames.length
                          ? widget.shaderNames[widget.currentShaderIndex]
                          : '?',
                      style: const TextStyle(
                        color: Colors.cyanAccent,
                        fontSize: 13,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // 2: MIDI status (focus 2)
            GestureDetector(
              onTap: toggleDeviceList,
              child: Container(
                decoration: BoxDecoration(
                  color: !expanded && _focusIndex == 2
                      ? Colors.cyan.withValues(alpha: 0.25)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
                ),
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: (midiActive || rndGenOn)
                            ? Colors.green
                            : midiConnected
                                ? Colors.amber
                                : Colors.white24,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      midiConnected ? 'MIDI  $midiDeviceName' : 'MIDI',
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 13,
                        fontFamily: 'monospace',
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      expanded ? Icons.expand_less : Icons.expand_more,
                      color: !expanded && _focusIndex == 2
                          ? Colors.cyan
                          : Colors.white38,
                      size: 16,
                    ),
                  ],
                ),
              ),
            ),
            // Loading
            if (loading)
              Padding(
                padding: const EdgeInsets.only(left: 20, top: 4),
                child: SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white38,
                  ),
                ),
              ),
            // Expanded device list (4 sections)
            if (menuOpen && !loading)
              Container(
                margin: const EdgeInsets.only(left: 12, top: 6),
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // MIDI DEVICE list only
                    const Padding(
                      padding: EdgeInsets.only(top: 4, bottom: 2),
                      child: Text(
                        'MIDI DEVICE',
                        style: TextStyle(color: Colors.cyan, fontSize: 11, fontFamily: 'monospace', fontWeight: FontWeight.bold),
                      ),
                    ),
                    for (int i = 0; i < _getDeviceCount(); i++)
                      _DeviceItem(
                        name: devices![i]['name'] as String? ?? 'Unknown',
                        isConnected: midiConnected && (devices![i]['id'] as int?) == midiDeviceId,
                        isSelected: _deviceItemIndex == i,
                        onTap: devices![i]['id'] != null
                            ? () => connect(devices![i]['id'] as int)
                            : null,
                      ),
                    if (_getDeviceCount() == 0)
                      const Padding(
                        padding: EdgeInsets.only(left: 12, top: 2),
                        child: Text('No devices', style: TextStyle(color: Colors.white38, fontSize: 11, fontFamily: 'monospace')),
                      ),
                    if (_diagnosticError.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3, left: 6),
                        child: Text(
                          _diagnosticError,
                          style: const TextStyle(
                            color: Colors.orangeAccent,
                            fontSize: 11,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 2),
            // 3: MIDI CH IN (collapsed)
            buildRow(
              label: 'MIDI CH IN',
              value: midiCh == -1 ? 'ANY' : (midiCh + 1).toString().padLeft(2, '0'),
              focusIdx: 3,
              onTap: toggleDeviceList,
            ),
            // 4: MIDI CH OUT (collapsed)
            buildRow(
              label: 'MIDI CH OUT',
              value: midiOutCh == -1 ? 'ANY' : (midiOutCh + 1).toString().padLeft(2, '0'),
              focusIdx: 4,
              onTap: toggleDeviceList,
            ),
            // 5: INSTR (collapsed)
            buildRow(
              label: 'INSTR',
              value: midiPg >= 0 && midiPg < _instrumentNames.length ? _instrumentNames[midiPg] : '---',
              focusIdx: 5,
              onTap: toggleDeviceList,
            ),
            // 6: BPM (collapsed)
            buildRow(
              label: 'BPM',
              value: ref.watch(bpmProvider) > 0 ? ref.watch(bpmProvider).toInt().toString() : '120',
              focusIdx: 6,
              onTap: toggleDeviceList,
            ),
            // 7: NOTE (collapsed)
            buildRow(
              label: 'NOTE',
              value: _noteDividerLabel(ref.watch(noteDividerProvider)),
              focusIdx: 7,
              onTap: toggleDeviceList,
            ),
            const SizedBox(height: 2),
            // 8: Close Menu
            GestureDetector(
              onTap: widget.onCloseOverlay,
              child: Container(
                decoration: BoxDecoration(
                  color: !expanded && _focusIndex == 8
                      ? Colors.cyan.withValues(alpha: 0.25)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
                ),
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
                child: Text(
                  '[X]  Close Menu',
                  style: TextStyle(
                    color: focusColor(8),
                    fontSize: 13,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ),
            const SizedBox(height: 2),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.cyan.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.cyan.withValues(alpha: 0.4)),
              ),
              child: const Text(
                '/cc1  /cc2  /cc3  /cc4',
                style: TextStyle(
                  color: Colors.cyanAccent,
                  fontSize: 14,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 4),
            _ParamBar(label: 'cc1  Speed', value: cc1),
            _ParamBar(label: 'cc2  Grid', value: cc2),
            _ParamBar(label: 'cc3  Lines', value: cc3),
            _ParamBar(label: 'cc4  Distort', value: cc4),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.orange.withValues(alpha: 0.4)),
              ),
              child: const Text(
                'FX  EFFECTS',
                style: TextStyle(
                  color: Colors.orangeAccent,
                  fontSize: 13,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 4),
            _ParamBar(label: 'FX1  Invert', value: cc5),
            _ParamBar(label: 'FX2  GLITCH', value: cc6),
            _ParamBar(label: 'FX3  Mirror', value: cc7),
            _ParamBar(label: 'FX4  Color', value: cc8),
          ],
        ),
      ),
    );
  }
}

class _DeviceItem extends StatelessWidget {
  final String name;
  final bool isConnected;
  final bool isSelected;
  final VoidCallback? onTap;

  const _DeviceItem({
    required this.name,
    required this.isConnected,
    required this.isSelected,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = isSelected
        ? Colors.cyan.withValues(alpha: 0.25)
        : Colors.transparent;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(4),
        ),
        padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isConnected)
              const Padding(
                padding: EdgeInsets.only(right: 4),
                child: Icon(Icons.check_circle, color: Colors.green, size: 12),
              ),
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? Colors.cyan : Colors.transparent,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              name,
              style: TextStyle(
                color: isConnected
                    ? Colors.greenAccent
                    : isSelected
                        ? Colors.white
                        : Colors.white70,
                fontSize: 12,
                fontFamily: 'monospace',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  final String label;
  final bool active;
  final bool rxActive;

  const _StatusRow({
    required this.label,
    required this.active,
    required this.rxActive,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: rxActive
                  ? Colors.green
                  : active
                      ? Colors.amber
                      : Colors.white24,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 14,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }
}

class _ParamBar extends StatelessWidget {
  final String label;
  final double value;

  const _ParamBar({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 90,
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.white54,
                fontSize: 11,
                fontFamily: 'monospace',
              ),
            ),
          ),
          Container(
            width: 100,
            height: 6,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3),
              color: Colors.white12,
            ),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: value.clamp(0.0, 1.0),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(3),
                  color: Colors.cyan.withValues(alpha: 0.8),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 35,
            child: Text(
              value.toStringAsFixed(2),
              style: const TextStyle(
                color: Colors.white38,
                fontSize: 11,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
