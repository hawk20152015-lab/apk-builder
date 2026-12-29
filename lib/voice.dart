import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'app_state.dart';

/// الصوت: إذا موجود تسجيل بشري بـ `assets/audio/KEY.mp3` يشغله،
/// وإذا ماكو يقرأ الجملة بصوت الجهاز (مؤقتاً لحد ما تنسجل الأصوات العراقية).
class VoiceService {
  final AppState state;
  VoiceService(this.state);

  final ValueNotifier<bool> speaking = ValueNotifier(false);
  FlutterTts? _tts;
  AudioPlayer? _player;
  Set<String> _audioAssets = {};
  bool _ttsReady = false;

  Future<void> init() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      _audioAssets = manifest.listAssets().where((a) => a.startsWith('assets/audio/')).toSet();
    } catch (_) {}
    try {
      final tts = FlutterTts();
      _tts = tts;
      tts.setStartHandler(() => speaking.value = true);
      tts.setCompletionHandler(() => speaking.value = false);
      tts.setCancelHandler(() => speaking.value = false);
      tts.setErrorHandler((_) => speaking.value = false);
      await tts.setLanguage('ar');
      await tts.setSpeechRate(state.settings.speechRate);
      await tts.setVolume(state.settings.volume);
      await tts.setPitch(1.05);
      _ttsReady = true;
    } catch (_) {
      _ttsReady = false;
    }
  }

  bool hasRecording(String key) => _audioAssets.contains('assets/audio/$key.mp3');

  Future<void> say(String text, {String? audioKey}) async {
    if (!state.settings.voiceOn) return;
    await stop();
    try {
      if (audioKey != null && hasRecording(audioKey)) {
        final p = _player ??= AudioPlayer()..onPlayerComplete.listen((_) => speaking.value = false);
        speaking.value = true;
        await p.setVolume(state.settings.volume);
        await p.play(AssetSource('audio/$audioKey.mp3'));
        return;
      }
      if (_ttsReady && _tts != null) {
        await _tts!.setSpeechRate(state.settings.speechRate);
        await _tts!.setVolume(state.settings.volume);
        await _tts!.speak(text);
      }
    } catch (_) {
      speaking.value = false;
    }
  }

  Future<void> stop() async {
    try {
      if (_player != null) await _player!.stop();
      if (_ttsReady) await _tts?.stop();
    } catch (_) {}
    speaking.value = false;
  }
}
