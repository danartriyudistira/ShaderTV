import 'package:flutter_riverpod/flutter_riverpod.dart';

final cc1Provider = StateProvider<double>((ref) => 0.5);
final cc2Provider = StateProvider<double>((ref) => 0.5);
final cc3Provider = StateProvider<double>((ref) => 0.4);
final cc4Provider = StateProvider<double>((ref) => 0.24);

// Effect sliders (cc5-cc8)
final cc5Provider = StateProvider<double>((ref) => 0.0); // Invert + Flicker Speed
final cc6Provider = StateProvider<double>((ref) => 0.0); // RGB Shift + Glitch + Speed
final cc7Provider = StateProvider<double>((ref) => 0.0); // Mirror Variable
final cc8Provider = StateProvider<double>((ref) => 0.0); // Combined Color Effects

final bpmProvider = StateProvider<double>((ref) => 120.0);

final oscIpProvider = StateProvider<String>((ref) => '?.?.?.?');
final oscListeningProvider = StateProvider<bool>((ref) => false);
final oscLastReceivedProvider = StateProvider<DateTime?>((ref) => null);
final oscPortProvider = StateProvider<int>((ref) => 9000);

final midiConnectedProvider = StateProvider<bool>((ref) => false);
final midiDeviceNameProvider = StateProvider<String>((ref) => '');
final midiDeviceIdProvider = StateProvider<int>((ref) => -1);
final midiLastReceivedProvider = StateProvider<DateTime?>((ref) => null);
final midiDevicesProvider = StateProvider<List<Map<String, dynamic>>>((ref) => []);
final midiChannelProvider = StateProvider<int>((ref) => -1);
final midiProgramProvider = StateProvider<int>((ref) => 3); // Sine Pad
final randomGenEnabledProvider = StateProvider<bool>((ref) => true);
final noteDividerProvider = StateProvider<int>((ref) => 4); // 1/16

// MIDI Output
final midiOutEnabledProvider = StateProvider<bool>((ref) => true);
final midiOutChannelProvider = StateProvider<int>((ref) => -1); // -1=ANY, 0-15

// Shader
final shaderIndexProvider = StateProvider<int>((ref) => 0);
final shaderNamesProvider = StateProvider<List<String>>((ref) => ['Default']);
final shaderConnectedProvider = StateProvider<bool>((ref) => false);
