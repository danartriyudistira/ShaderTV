import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../connectivity/midi/midi_source.dart';
import '../../state/slider_state.dart';

String _noteDividerLabel(int div) {
  switch (div) {
    case 1: return '1/4';
    case 2: return '1/8';
    case 4: return '1/16';
    case 8: return '1/32';
    default: return '1/4';
  }
}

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

class StatusOverlay extends ConsumerStatefulWidget {
  final Future<List<Map<String, dynamic>>> Function() onListDevices;
  final Future<bool> Function(int deviceId) onConnectDevice;
  final MidiSource? midiSource;
  final VoidCallback? onCloseOverlay;
  final VoidCallback? onResetAudio;
  final void Function(int program)? onSetProgram;

  const StatusOverlay({
    super.key,
    required this.onListDevices,
    required this.onConnectDevice,
    this.midiSource,
    this.onCloseOverlay,
    this.onResetAudio,
    this.onSetProgram,
  });

  @override
  StatusOverlayState createState() => StatusOverlayState();
}

class StatusOverlayState extends ConsumerState<StatusOverlay> {
  bool expanded = false;
  List<Map<String, dynamic>>? devices;
  bool loading = false;
  int selectedIndex = 0;
  bool _toggling = false;
  String _diagnosticError = '';
  int _focusIndex = 0; // 0=midi-status, 1=channel, 2=instr, 3=bpm, 4=note, 5=close, 6=reset

  int get _deviceCount => 1 + (devices?.length ?? 0);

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
        selectedIndex = 0;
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
    ref.read(randomGenEnabledProvider.notifier).state = false;
    setState(() => loading = true);
    try {
      await widget.onConnectDevice(deviceId);
    } catch (_) {}
    if (!mounted) return;
    setState(() => loading = false);
    // Keep device list open briefly to show green indicator
    Future.delayed(const Duration(milliseconds: 500), () {
      if (mounted) closeDeviceList();
    });
  }

  void _toggleRndGen() {
    final cur = ref.read(randomGenEnabledProvider);
    ref.read(randomGenEnabledProvider.notifier).state = !cur;
    closeDeviceList();
  }

  KeyEventResult handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    if (expanded && devices != null) {
      switch (event.logicalKey) {
        case LogicalKeyboardKey.arrowDown:
          setState(() => selectedIndex = (selectedIndex + 1) % _deviceCount);
          return KeyEventResult.handled;
        case LogicalKeyboardKey.arrowUp:
          setState(() => selectedIndex = (selectedIndex - 1 + _deviceCount) % _deviceCount);
          return KeyEventResult.handled;
        case LogicalKeyboardKey.enter:
        case LogicalKeyboardKey.select:
          if (selectedIndex == 0) {
            _toggleRndGen();
          } else {
            final id = devices![selectedIndex - 1]['id'] as int?;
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

    if (!expanded) {
      switch (event.logicalKey) {
        case LogicalKeyboardKey.arrowUp:
          setState(() => _focusIndex = _focusIndex > 0 ? _focusIndex - 1 : 6);
          return KeyEventResult.handled;
        case LogicalKeyboardKey.arrowDown:
          setState(() => _focusIndex = _focusIndex < 6 ? _focusIndex + 1 : 0);
          return KeyEventResult.handled;
        case LogicalKeyboardKey.arrowLeft:
          if (_focusIndex == 1) {
            final ch = ref.read(midiChannelProvider);
            ref.read(midiChannelProvider.notifier).state = ch > -1 ? ch - 1 : 15;
          } else if (_focusIndex == 2) {
            final pg = ref.read(midiProgramProvider);
            ref.read(midiProgramProvider.notifier).state = pg > 0 ? pg - 1 : _instrumentNames.length - 1;
          } else if (_focusIndex == 3) {
            final bpm = ref.read(bpmProvider);
            final next = bpm > 0 ? (bpm - 5.0) : 120.0;
            ref.read(bpmProvider.notifier).state = next.clamp(40.0, 240.0);
          } else if (_focusIndex == 4) {
            final cur = ref.read(noteDividerProvider);
            final values = [1, 2, 4, 8];
            final idx = values.indexOf(cur);
            ref.read(noteDividerProvider.notifier).state = idx > 0 ? values[idx - 1] : values.last;
          }
          return KeyEventResult.handled;
        case LogicalKeyboardKey.arrowRight:
          if (_focusIndex == 1) {
            final ch = ref.read(midiChannelProvider);
            ref.read(midiChannelProvider.notifier).state = ch < 15 ? ch + 1 : -1;
          } else if (_focusIndex == 2) {
            final pg = ref.read(midiProgramProvider);
            ref.read(midiProgramProvider.notifier).state = pg < _instrumentNames.length - 1 ? pg + 1 : 0;
          } else if (_focusIndex == 3) {
            final bpm = ref.read(bpmProvider);
            final next = bpm > 0 ? (bpm + 5.0) : 125.0;
            ref.read(bpmProvider.notifier).state = next.clamp(40.0, 240.0);
          } else if (_focusIndex == 4) {
            final cur = ref.read(noteDividerProvider);
            final values = [1, 2, 4, 8];
            final idx = values.indexOf(cur);
            ref.read(noteDividerProvider.notifier).state = idx < values.length - 1 ? values[idx + 1] : values.first;
          }
          return KeyEventResult.handled;
        case LogicalKeyboardKey.enter:
        case LogicalKeyboardKey.select:
          if (_focusIndex == 5) {
            widget.onCloseOverlay?.call();
          } else if (_focusIndex == 6) {
            widget.onResetAudio?.call();
          } else {
            toggleDeviceList();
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

    final oscActive = lastOscRx != null &&
        DateTime.now().difference(lastOscRx).inMilliseconds < 1500;
    final midiActive = lastMidiRx != null &&
        DateTime.now().difference(lastMidiRx).inMilliseconds < 1500;

    final menuOpen = expanded && devices != null;

    Color focusColor(int idx) =>
        !expanded && _focusIndex == idx ? Colors.cyan : Colors.white38;

    return Positioned(
      left: 24,
      bottom: 24,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(12),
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
            // MIDI status row (focus 0)
            GestureDetector(
              onTap: toggleDeviceList,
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
                      width: 12,
                      height: 12,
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
                      rndGenOn
                          ? 'MIDI  RND GEN'
                          : (midiConnected ? 'MIDI  $midiDeviceName' : 'MIDI'),
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 16,
                        fontFamily: 'monospace',
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      expanded ? Icons.expand_less : Icons.expand_more,
                      color: !expanded && _focusIndex == 0
                          ? Colors.cyan
                          : Colors.white38,
                      size: 18,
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
            // Device list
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
                    // RND GEN virtual device
                    _DeviceItem(
                      name: 'RND GEN',
                      isConnected: rndGenOn,
                      isSelected: selectedIndex == 0,
                      onTap: _toggleRndGen,
                    ),
                    // Real USB devices
                    for (int i = 0; i < (devices?.length ?? 0); i++)
                      _DeviceItem(
                        name: devices![i]['name'] as String? ?? 'Unknown',
                        isConnected: midiConnected && (devices![i]['id'] as int?) == midiDeviceId,
                        isSelected: selectedIndex == i + 1,
                        onTap: devices![i]['id'] != null
                            ? () => connect(devices![i]['id'] as int)
                            : null,
                      ),
                    if (devices != null && devices!.isEmpty && _diagnosticError.isNotEmpty)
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
            // MIDI CH row
            GestureDetector(
              onTap: toggleDeviceList,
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
                    const Text(
                      'MIDI CH',
                      style: TextStyle(
                        color: Colors.white54,
                        fontSize: 14,
                        fontFamily: 'monospace',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '◀',
                      style: TextStyle(
                        color: focusColor(1),
                        fontSize: 14,
                        fontFamily: 'monospace',
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      midiCh == -1 ? 'ANY' : (midiCh + 1).toString().padLeft(2, '0'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '▶',
                      style: TextStyle(
                        color: focusColor(1),
                        fontSize: 14,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // INSTR row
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
                    const Text(
                      'INSTR',
                      style: TextStyle(
                        color: Colors.white54,
                        fontSize: 14,
                        fontFamily: 'monospace',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '◀',
                      style: TextStyle(
                        color: focusColor(2),
                        fontSize: 14,
                        fontFamily: 'monospace',
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      midiPg >= 0 && midiPg < _instrumentNames.length
                          ? _instrumentNames[midiPg]
                          : '---',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '▶',
                      style: TextStyle(
                        color: focusColor(2),
                        fontSize: 14,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // BPM row
            GestureDetector(
              onTap: toggleDeviceList,
              child: Container(
                decoration: BoxDecoration(
                  color: !expanded && _focusIndex == 3
                      ? Colors.cyan.withValues(alpha: 0.25)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
                ),
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'BPM',
                      style: TextStyle(
                        color: Colors.white54,
                        fontSize: 14,
                        fontFamily: 'monospace',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '◀',
                      style: TextStyle(
                        color: focusColor(3),
                        fontSize: 14,
                        fontFamily: 'monospace',
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      ref.watch(bpmProvider) > 0
                          ? ref.watch(bpmProvider).toInt().toString()
                          : '120',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '▶',
                      style: TextStyle(
                        color: focusColor(3),
                        fontSize: 14,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // NOTE row
            GestureDetector(
              onTap: toggleDeviceList,
              child: Container(
                decoration: BoxDecoration(
                  color: !expanded && _focusIndex == 4
                      ? Colors.cyan.withValues(alpha: 0.25)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
                ),
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'NOTE',
                      style: TextStyle(
                        color: Colors.white54,
                        fontSize: 14,
                        fontFamily: 'monospace',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '◀',
                      style: TextStyle(
                        color: focusColor(4),
                        fontSize: 14,
                        fontFamily: 'monospace',
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _noteDividerLabel(ref.watch(noteDividerProvider)),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '▶',
                      style: TextStyle(
                        color: focusColor(4),
                        fontSize: 14,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            // Close button
            GestureDetector(
              onTap: widget.onCloseOverlay,
              child: Container(
                decoration: BoxDecoration(
                  color: !expanded && _focusIndex == 5
                      ? Colors.cyan.withValues(alpha: 0.25)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
                ),
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
                child: Text(
                  '[X]  Close Menu',
                  style: TextStyle(
                    color: focusColor(5),
                    fontSize: 14,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ),
            const SizedBox(height: 3),
            // Reset Audio button
            GestureDetector(
              onTap: widget.onResetAudio,
              child: Container(
                decoration: BoxDecoration(
                  color: !expanded && _focusIndex == 6
                      ? Colors.cyan.withValues(alpha: 0.25)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
                ),
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
                child: Text(
                  '[R]  Reset Audio',
                  style: TextStyle(
                    color: focusColor(6),
                    fontSize: 14,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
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
                  fontSize: 15,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 10),
            _ParamBar(label: 'cc1  Speed', value: cc1),
            _ParamBar(label: 'cc2  Grid', value: cc2),
            _ParamBar(label: 'cc3  Lines', value: cc3),
            _ParamBar(label: 'cc4  Distort', value: cc4),
            const SizedBox(height: 6),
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
                  fontSize: 14,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 6),
            _ParamBar(label: 'FX1  Invert', value: cc5),
            _ParamBar(label: 'FX2  RGB/Glitch', value: cc6),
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
        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isConnected)
              const Padding(
                padding: EdgeInsets.only(right: 6),
                child: Icon(Icons.check_circle, color: Colors.green, size: 14),
              ),
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? Colors.cyan : Colors.transparent,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              name,
              style: TextStyle(
                color: isConnected
                    ? Colors.greenAccent
                    : isSelected
                        ? Colors.white
                        : Colors.white70,
                fontSize: 14,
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
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: rxActive
                  ? Colors.green
                  : active
                      ? Colors.amber
                      : Colors.white24,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 16,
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
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.white54,
                fontSize: 13,
                fontFamily: 'monospace',
              ),
            ),
          ),
          Container(
            width: 140,
            height: 8,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              color: Colors.white12,
            ),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: value.clamp(0.0, 1.0),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  color: Colors.cyan.withValues(alpha: 0.8),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 45,
            child: Text(
              value.toStringAsFixed(2),
              style: const TextStyle(
                color: Colors.white38,
                fontSize: 12,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
