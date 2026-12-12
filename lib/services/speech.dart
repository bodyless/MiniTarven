import 'package:flutter_tts/flutter_tts.dart';

class Speech {
  Speech() {
    _tts.setCompletionHandler(_idle);
    _tts.setCancelHandler(_idle);
    _tts.setErrorHandler((_) => _idle());
  }

  final FlutterTts _tts = FlutterTts();
  String? speakingId;
  void Function()? onIdle;

  Future<void> prepare() async {
    try {
      await _tts.setLanguage('zh-CN');
      await _tts.setSpeechRate(0.45);
    } catch (_) {
      // 手机没装中文语音引擎时，朗读时再提示失败。
    }
  }

  Future<void> toggle(String id, String text) async {
    if (speakingId == id) {
      await stop();
      return;
    }
    await _tts.stop();
    speakingId = id;
    await _tts.speak(text);
  }

  Future<void> stop() async {
    speakingId = null;
    await _tts.stop();
  }

  void _idle() {
    speakingId = null;
    onIdle?.call();
  }
}
