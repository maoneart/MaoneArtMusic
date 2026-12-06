import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AudioDspService extends ChangeNotifier {
  static final AudioDspService instance = AudioDspService._();
  AudioDspService._();

  final AndroidEqualizer equalizer = AndroidEqualizer();
  final AndroidLoudnessEnhancer loudnessEnhancer = AndroidLoudnessEnhancer();

  AudioPipeline createPipeline() {
    return AudioPipeline(
      androidAudioEffects: [equalizer, loudnessEnhancer],
    );
  }

  static const String _kEnabledKey = 'dsp_enabled_v1';
  static const String _kPresetKey = 'dsp_preset_v1';
  static const String _kClarityKey = 'dsp_clarity_db_v1';
  static const String _kBandsKey = 'dsp_band_gains_v1';

  // Normalized curve ratios (-1.0 to 1.0 of maxDecibels) for 5-band typical EQ
  static const Map<String, List<double>> presetCurves = {
    'Flat': [0.0, 0.0, 0.0, 0.0, 0.0],
    'DAP Studio': [0.22, 0.10, 0.0, 0.25, 0.35],
    'Jernih & Vokal': [-0.08, 0.15, 0.35, 0.42, 0.28],
    'Bass Boost': [0.60, 0.38, 0.05, 0.10, 0.20],
    'Akustik': [0.10, 0.20, 0.30, 0.25, 0.15],
  };

  static const Map<String, double> presetClarityDb = {
    'Flat': 0.0,
    'DAP Studio': 2.5,
    'Jernih & Vokal': 3.0,
    'Bass Boost': 1.5,
    'Akustik': 1.0,
  };

  bool _enabled = false;
  String _preset = 'Flat';
  double _clarityDb = 0.0; // 0.0 .. 8.0 dB
  List<double> _bandGains = [];
  double _minDb = -15.0;
  double _maxDb = 15.0;
  List<AndroidEqualizerBand> _bands = [];
  bool _initialized = false;

  bool get enabled => _enabled;
  String get preset => _preset;
  double get clarityDb => _clarityDb;
  double get minDb => _minDb;
  double get maxDb => _maxDb;
  List<AndroidEqualizerBand> get bands => _bands;
  List<double> get bandGains => _bandGains;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      _enabled = prefs.getBool(_kEnabledKey) ?? false;
      _preset = prefs.getString(_kPresetKey) ?? 'Flat';
      _clarityDb = (prefs.getDouble(_kClarityKey) ?? 0.0).clamp(0.0, 8.0);

      final savedBandsJson = prefs.getString(_kBandsKey);
      if (savedBandsJson != null) {
        final decoded = jsonDecode(savedBandsJson) as List<dynamic>;
        _bandGains = decoded.map((e) => (e as num).toDouble()).toList();
      }

      await _syncParametersFromHardware();
      await _applyToHardware();
      notifyListeners();
    } catch (e) {
      debugPrint('AudioDspService init notice: $e');
    }
  }

  Future<void> _syncParametersFromHardware() async {
    try {
      final params = await equalizer.parameters.timeout(const Duration(seconds: 3));
      _minDb = params.minDecibels;
      _maxDb = params.maxDecibels;
      _bands = params.bands;
      if (_bandGains.length != _bands.length) {
        _bandGains = _bands.map((b) => b.gain).toList();
      }
    } catch (e) {
      debugPrint('AudioDspService sync params notice: $e');
    }
  }

  Future<void> _applyToHardware() async {
    try {
      await equalizer.setEnabled(_enabled);
      await loudnessEnhancer.setEnabled(_enabled && _clarityDb > 0.05);
      // targetGain in just_audio AndroidLoudnessEnhancer is in decibels (double)
      await loudnessEnhancer.setTargetGain(_enabled ? _clarityDb : 0.0);

      if (_bands.isEmpty) {
        await _syncParametersFromHardware();
      }
      for (int i = 0; i < _bands.length && i < _bandGains.length; i++) {
        await _bands[i].setGain(_bandGains[i].clamp(_minDb, _maxDb));
      }
    } catch (e) {
      debugPrint('AudioDspService apply notice: $e');
    }
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kEnabledKey, _enabled);
      await prefs.setString(_kPresetKey, _preset);
      await prefs.setDouble(_kClarityKey, _clarityDb);
      await prefs.setString(_kBandsKey, jsonEncode(_bandGains));
    } catch (_) {}
  }

  Future<void> setEnabled(bool value) async {
    _enabled = value;
    await _applyToHardware();
    await _save();
    notifyListeners();
  }

  Future<void> applyPreset(String name) async {
    final curve = presetCurves[name];
    if (curve == null) return;
    if (_bands.isEmpty) {
      await _syncParametersFromHardware();
    }
    _enabled = name != 'Flat' ? true : _enabled;
    _preset = name;
    _clarityDb = presetClarityDb[name] ?? 0.0;

    final span = _maxDb > 0 ? _maxDb : 15.0;
    final count = _bands.isNotEmpty ? _bands.length : curve.length;
    _bandGains = List<double>.generate(count, (i) {
      final curveIdx = (i * (curve.length - 1) / (count > 1 ? count - 1 : 1)).round().clamp(0, curve.length - 1);
      return (curve[curveIdx] * span).clamp(_minDb, _maxDb);
    });

    await _applyToHardware();
    await _save();
    notifyListeners();
  }

  Future<void> setClarityDb(double db) async {
    _clarityDb = db.clamp(0.0, 8.0);
    if (_clarityDb > 0.05 && !_enabled) {
      _enabled = true;
    }
    _preset = 'Custom';
    await _applyToHardware();
    await _save();
    notifyListeners();
  }

  Future<void> setBandGain(int index, double db) async {
    if (index < 0 || index >= _bandGains.length) return;
    _bandGains[index] = db.clamp(_minDb, _maxDb);
    if (!_enabled) _enabled = true;
    _preset = 'Custom';
    try {
      if (index < _bands.length) {
        await _bands[index].setGain(_bandGains[index]);
      }
      await equalizer.setEnabled(_enabled);
    } catch (_) {}
    await _save();
    notifyListeners();
  }

  Future<void> reset() async {
    _enabled = false;
    _preset = 'Flat';
    _clarityDb = 0.0;
    _bandGains = List<double>.filled(_bands.isNotEmpty ? _bands.length : 5, 0.0);
    await _applyToHardware();
    await _save();
    notifyListeners();
  }
}
