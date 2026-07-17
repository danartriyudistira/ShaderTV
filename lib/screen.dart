import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:syntetika_tv_common/syntetika_tv_common.dart';
import 'audio/audio_engine.dart';
import 'audio/random_gen.dart';
import 'connectivity/input_router.dart';
import 'shaders/shader_manager.dart';
import 'shaders/tcp_server.dart';
import 'state/slider_state.dart';
import 'ui/widgets/status_overlay.dart';

class _Trigger {
  final int type;
  final double seed;
  final double pitch;
  final double velocity;
  final double startTime;
  const _Trigger(this.type, this.seed, this.pitch, this.velocity, this.startTime);
}

class ShaderScreen extends ConsumerStatefulWidget {
  const ShaderScreen({super.key});

  @override
  ConsumerState<ShaderScreen> createState() => _ShaderScreenState();
}

class _ShaderScreenState extends ConsumerState<ShaderScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final ShaderManager _shaders = ShaderManager();
  late final Ticker _ticker;
  final Stopwatch _stopwatch = Stopwatch();
  final TcpServer _tcpServer = TcpServer();
  InputRouter? _router;
  final AudioEngine _audioEngine = AudioEngine();
  static const _wakeLockChannel = MethodChannel('com.syntetika.shader_tv/wakelock');
  bool _showStatus = true;
  int _midiChannel = 0;
  int _midiProgram = 0;
  final _statusOverlayKey = GlobalKey<StatusOverlayState>();
  final List<_Trigger> _triggers = [];
  final Random _random = Random();
  final RandomNoteGenerator _randomGen = RandomNoteGenerator();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _stopwatch.start();
    _ticker = createTicker((_) {
      if (mounted) setState(() {});
    })..start();
    _initShaders();
    _initTcpServer();
    _initInputs();
    _audioEngine.start();
    _wakeLockChannel.invokeMethod('acquire');

    _randomGen.onNote = (pitch, velocity) {
      _addTrigger(pitch / 127.0, velocity / 127.0);
      _audioEngine.noteOn(0, pitch, velocity);

      // MIDI Output
      if (ref.read(midiOutEnabledProvider)) {
        final midiOutCh = ref.read(midiOutChannelProvider);
        _router?.midi.sendNoteOn(midiOutCh < 0 ? 0 : midiOutCh, pitch, velocity);
      }
    };
    _randomGen.onNoteOff = (pitch) {
      _audioEngine.noteOff(0, pitch);

      // MIDI Output
      if (ref.read(midiOutEnabledProvider)) {
        final midiOutCh = ref.read(midiOutChannelProvider);
        _router?.midi.sendNoteOff(midiOutCh < 0 ? 0 : midiOutCh, pitch);
      }
    };
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _randomGen.stop();
    _router?.dispose();
    _audioEngine.dispose();
    _shaders.clear();
    _tcpServer.stop();
    _wakeLockChannel.invokeMethod('release');
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        // App came back to foreground - resume random generator if it was enabled
        final rndGenOn = ref.read(randomGenEnabledProvider);
        if (rndGenOn && !_randomGen.enabled) {
          final bpm = ref.read(bpmProvider);
          final noteDiv = ref.read(noteDividerProvider);
          _randomGen.setBpm(bpm > 0.0 ? bpm : 120.0);
          _randomGen.setNoteDivider(noteDiv);
          _randomGen.start();
        }
        break;
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
        // App going to background - stop random generator
        if (_randomGen.enabled) {
          _randomGen.stop();
        }
        break;
    }
  }

  Future<void> _initShaders() async {
    await _shaders.load(0);
    if (mounted) {
      ref.read(shaderNamesProvider.notifier).state = _shaders.slotNames;
      setState(() {});
    }
  }

  void _switchShader(int index) {
    _shaders.load(index);
    ref.read(shaderIndexProvider.notifier).state = index;
    setState(() {});
  }

  Future<void> _initTcpServer() async {
    await _tcpServer.start(9120, onReceived: (name, source) {
      if (!mounted) return;
      _shaders.addCustomShader(name, source).then((newIndex) {
        if (mounted) {
          _switchShader(newIndex);
          ref.read(shaderNamesProvider.notifier).state = _shaders.slotNames;
          ref.read(shaderConnectedProvider.notifier).state = true;
        }
      });
    });
  }

  void _onInput(String address, double value) {
    if (!mounted) return;
    final now = DateTime.now();
    final v = value.clamp(0.0, 1.0);

    final index = _resolveCcIndex(address);
    if (index != null) {
      ref.read(oscLastReceivedProvider.notifier).state = now;
      ref.read(midiLastReceivedProvider.notifier).state = now;
      _setCc(index, v);
      return;
    }
    if (address == '/bpm' || address.endsWith('/bpm')) {
      ref.read(bpmProvider.notifier).state = value;
    }
  }

  void _initInputs() {
    final port = ref.read(oscPortProvider);
    _router = InputRouter(oscPort: port);

    _router!.startOsc(_onInput).then((_) {
      if (mounted) {
        ref.read(oscListeningProvider.notifier).state = _router!.osc.isRunning;
        _updateDeviceIp();
      }
    });

    _router!.startMidi(_onInput).then((_) {
      if (mounted) {
        _router!.midi.onNoteOn = (channel, note, velocity) {
          if (_midiChannel == -1 || channel == _midiChannel) {
            _audioEngine.noteOn(channel, note, velocity);
            _addTrigger(note / 127.0, velocity / 127.0);
          }
        };
        _router!.midi.onNoteOff = (channel, note) {
          if (_midiChannel == -1 || channel == _midiChannel) {
            _audioEngine.noteOff(channel, note);
          }
        };
        ref.read(midiConnectedProvider.notifier).state = _router!.midi.isConnected;
        ref.read(midiDeviceNameProvider.notifier).state = _router!.midi.name;
        ref.read(midiDeviceIdProvider.notifier).state = _router!.midi.connectedDeviceId;
      }
    });
  }

  int? _resolveCcIndex(String address) {
    for (final prefix in const ['/cc', '/CC', '/midi/cc', '/MIDI/CC', '/1/fader', '/slider', '/param', '/fader']) {
      for (int i = 1; i <= 8; i++) {
        if (address == '$prefix$i') return i;
      }
    }
    final parts = address.split('/');
    for (int i = 1; i <= 8; i++) {
      if (parts.contains('cc$i') || parts.contains('CC$i')) return i;
    }
    return null;
  }

  void _setCc(int index, double v) {
    switch (index) {
      case 1:
        ref.read(cc1Provider.notifier).state = v;
      case 2:
        ref.read(cc2Provider.notifier).state = v;
      case 3:
        ref.read(cc3Provider.notifier).state = v;
      case 4:
        ref.read(cc4Provider.notifier).state = v;
      case 5:
        ref.read(cc5Provider.notifier).state = v;
      case 6:
        ref.read(cc6Provider.notifier).state = v;
      case 7:
        ref.read(cc7Provider.notifier).state = v;
      case 8:
        ref.read(cc8Provider.notifier).state = v;
    }
  }

  void _addTrigger(double pitch, double vel) {
    final now = _stopwatch.elapsedMilliseconds / 1000.0;
    if (_triggers.length >= Uniforms.kMaxTriggers) {
      _triggers.removeAt(0);
    }
    _triggers.add(_Trigger(
      _random.nextInt(5) + 1,
      _random.nextDouble(),
      pitch.clamp(0.0, 1.0),
      vel.clamp(0.0, 1.0),
      now,
    ));
  }

  Future<void> _updateDeviceIp() async {
    try {
      final interfaces = await NetworkInterface.list(
        includeLoopback: false,
        type: InternetAddressType.IPv4,
      );
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          final ip = addr.address;
          if (!ip.startsWith('127.') && !ip.startsWith('169.254.')) {
            ref.read(oscIpProvider.notifier).state = ip;
            return;
          }
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final cc1 = ref.watch(cc1Provider);
    final cc2 = ref.watch(cc2Provider);
    final cc3 = ref.watch(cc3Provider);
    final cc4 = ref.watch(cc4Provider);
    final cc5 = ref.watch(cc5Provider);
    final cc6 = ref.watch(cc6Provider);
    final cc7 = ref.watch(cc7Provider);
    final cc8 = ref.watch(cc8Provider);
    final rndGenOn = ref.watch(randomGenEnabledProvider);
    final bpm = ref.watch(bpmProvider);
    final noteDiv = ref.watch(noteDividerProvider);
    if (rndGenOn && !_randomGen.enabled) {
      _randomGen.setBpm(bpm > 0.0 ? bpm : 120.0);
      _randomGen.setNoteDivider(noteDiv);
      _randomGen.start();
    } else if (!rndGenOn && _randomGen.enabled) {
      _randomGen.stop();
    } else if (rndGenOn) {
      if (bpm > 0.0) _randomGen.setBpm(bpm);
      _randomGen.setNoteDivider(noteDiv);
    }
    _midiChannel = ref.watch(midiChannelProvider);
    final pg = ref.watch(midiProgramProvider);
    if (pg != _midiProgram) {
      _midiProgram = pg;
      _audioEngine.setProgram(pg);
    }

    final t = _stopwatch.elapsedMilliseconds / 1000.0;

    final decayTime = 0.5 + cc2 * 2.5;
    _triggers.removeWhere((tr) => t - tr.startTime > decayTime);

    final triggerData = _triggers.map((tr) => TriggerData(
      tr.type.toDouble(),
      tr.seed,
      tr.pitch,
      tr.velocity,
      (t - tr.startTime).clamp(0.0, decayTime),
    )).toList();

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;

        if (_showStatus) {
          final overlay = _statusOverlayKey.currentState;
          if (overlay != null) {
            final result = overlay.handleKeyEvent(event);
            if (result == KeyEventResult.handled) return KeyEventResult.handled;
          }
        }

         switch (event.logicalKey) {
          case LogicalKeyboardKey.enter:
          case LogicalKeyboardKey.select:
          case LogicalKeyboardKey.space:
            setState(() => _showStatus = !_showStatus);
            return KeyEventResult.handled;
          default:
            return KeyEventResult.ignored;
        }
      },
      child: GestureDetector(
        onTap: () => setState(() => _showStatus = !_showStatus),
        child: Stack(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth > 0 ? constraints.maxWidth : 1.0;
              final h = constraints.maxHeight > 0 ? constraints.maxHeight : 1.0;
              final uniforms = Uniforms.build(
                time: t,
                width: w,
                height: h,
                cc1: cc1,
                cc2: cc2,
                cc3: cc3,
                cc4: cc4,
                cc5: cc5,
                cc6: cc6,
                cc7: cc7,
                cc8: cc8,
                triggers: triggerData,
              );

              return CustomPaint(
                painter: _Painter(program: _shaders.program, uniforms: uniforms),
                size: Size.infinite,
              );
            },
          ),
          if (_showStatus) StatusOverlay(
            key: _statusOverlayKey,
            onListDevices: () async {
              final list = await _router!.midi.listDevices();
              return list;
            },
            onConnectDevice: (id) => _router!.midi.connectDevice(id),
            midiSource: _router!.midi,
            onCloseOverlay: () => setState(() => _showStatus = false),
            onSetProgram: (p) => ref.read(midiProgramProvider.notifier).state = p,
            shaderNames: _shaders.slotNames,
            currentShaderIndex: _shaders.currentIndex,
            onSwitchShader: _switchShader,
          ),
        ],
      ),
      ),
    );
  }

}

class _Painter extends CustomPainter {
  final ui.FragmentProgram? program;
  final Float32List uniforms;

  _Painter({required this.program, required this.uniforms});

  @override
  void paint(Canvas canvas, Size size) {
    if (program == null) return;
    final shader = program!.fragmentShader();
    for (int i = 0; i < uniforms.length; i++) {
      shader.setFloat(i, uniforms[i]);
    }
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(covariant _Painter old) =>
      program != old.program || uniforms != old.uniforms;
}
