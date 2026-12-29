import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'extra_pages.dart';

/// Shared, safer voice typing used by Home and Chat.
class Voice {
  static final stt.SpeechToText _speech = stt.SpeechToText();
  static bool _ready = false;
  static void Function(String msg)? _onErr;
  static VoidCallback? _onDone;

  static String? _locale() {
    const m = {
      "English": "en_IN", "Telugu": "te_IN", "Hindi": "hi_IN", "Tamil": "ta_IN", "Kannada": "kn_IN",
      "Malayalam": "ml_IN", "Marathi": "mr_IN", "Bengali": "bn_IN", "Gujarati": "gu_IN", "Urdu": "ur_IN",
      "Telugu (English letters)": "en_IN",
    };
    return m[appLanguage]; // Auto -> phone's default voice language
  }

  static String _friendly(String code) {
    switch (code) {
      case "error_no_match":
      case "error_speech_timeout":
        return "Didn't catch that. Tap the mic and speak clearly.";
      case "error_network":
      case "error_network_timeout":
      case "error_server":
        return "Voice needs internet. Check your connection and try again.";
      case "error_audio":
      case "error_recognizer_busy":
      case "error_busy":
        return "Microphone is busy. Close other apps using it and try again.";
      case "error_permission":
      case "error_insufficient_permissions":
        return "Please allow Microphone for WHAT NOW AI in phone Settings > Apps.";
      case "error_language_not_supported":
      case "error_language_unavailable":
        return "This voice language isn't installed. Set AI reply language to Auto, or install it in Google app > Voice.";
      default:
        return "Voice didn't work ($code). Try again, or type instead.";
    }
  }

  static bool get listening => _speech.isListening;

  /// Starts listening. [onText] gets live words; [onFinal] gets the final sentence.
  static Future<bool> start({
    required BuildContext context,
    required void Function(String) onText,
    required void Function(String) onFinal,
    required VoidCallback onStop,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final status = await Permission.microphone.request();
    if (!status.isGranted) {
      messenger.showSnackBar(const SnackBar(content: Text("Please allow Microphone for WHAT NOW AI in phone Settings > Apps.")));
      return false;
    }
    _onErr = (m) => messenger.showSnackBar(SnackBar(content: Text(m)));
    _onDone = onStop;
    if (!_ready) {
      try {
        _ready = await _speech.initialize(
          onError: (e) {
            _onDone?.call();
            _onErr?.call(_friendly(e.errorMsg));
          },
          onStatus: (s) {
            if (s == "done" || s == "notListening") _onDone?.call();
          },
        );
      } catch (_) {
        _ready = false;
      }
    }
    if (!_ready) {
      messenger.showSnackBar(const SnackBar(content: Text("Voice typing isn't available. Install or update the Google app, then try again.")));
      return false;
    }
    if (_speech.isListening) await _speech.stop();

    String? loc = _locale();
    if (loc != null) {
      try {
        final locales = await _speech.locales();
        final ids = locales.map((l) => l.localeId.replaceAll('-', '_')).toSet();
        if (!ids.contains(loc)) loc = null; // fall back to phone default instead of erroring
      } catch (_) {
        loc = null;
      }
    }
    try {
      await _speech.listen(
        localeId: loc,
        listenFor: const Duration(seconds: 40),
        pauseFor: const Duration(seconds: 4),
        partialResults: true,
        cancelOnError: true,
        onResult: (r) {
          onText(r.recognizedWords);
          if (r.finalResult) {
            onStop();
            if (r.recognizedWords.trim().isNotEmpty) onFinal(r.recognizedWords.trim());
          }
        },
      );
      return true;
    } catch (e) {
      onStop();
      messenger.showSnackBar(SnackBar(content: Text("Voice didn't start. Try again. ($e)")));
      return false;
    }
  }

  static Future<void> stop() async {
    try { await _speech.stop(); } catch (_) {}
  }
}
