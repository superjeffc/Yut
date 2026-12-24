import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../utils/web_interop.dart';
import 'shop.dart';

class SoundService {
  static final SoundService instance = SoundService._internal();
  SoundService._internal();

  static const String defaultVoiceLang = 'ko';
  static const List<String> supportedVoiceLangs = ['ko', 'en'];
  static const Duration emoteVoiceCooldown = Duration(milliseconds: 1200);

  static const Set<String> validVoiceClipIds = {
    'roll_do',
    'roll_gae',
    'roll_geol',
    'roll_yut',
    'roll_mo',
    'roll_backdo',
    'event_capture',
    'event_stack',
    'event_finish',
    'event_win',
    'event_lose',
    'emote_nice_roll',
    'emote_nooo',
    'emote_lucky',
    'emote_lets_go',
    'emote_oops',
    'emote_gg',
  };

  final Map<String, Uint8List> _nativeWavCache = {};
  AudioPlayer? _sfxPlayer;
  AudioPlayer? _voicePlayer;
  bool _nativeAudioUnavailable = false;
  int _voicePlaySeq = 0;
  DateTime? _lastEmoteVoiceAt;

  @visibleForTesting
  DateTime Function() clock = DateTime.now;

  @visibleForTesting
  void Function(String lang, String clipId)? debugVoicePlaybackObserver;

  @visibleForTesting
  VoidCallback? debugVoiceStopObserver;

  @visibleForTesting
  void resetVoiceStateForTest() {
    _lastEmoteVoiceAt = null;
    _voicePlaySeq = 0;
    clock = DateTime.now;
    debugVoicePlaybackObserver = null;
    debugVoiceStopObserver = null;
  }

  static String normalizeVoiceLang(String? lang) {
    return lang == 'en' ? 'en' : defaultVoiceLang;
  }

  static String? rollVoiceClip(int rollValue) {
    switch (rollValue) {
      case 1:
        return 'roll_do';
      case 2:
        return 'roll_gae';
      case 3:
        return 'roll_geol';
      case 4:
        return 'roll_yut';
      case 5:
        return 'roll_mo';
      case -1:
        return 'roll_backdo';
      default:
        return null;
    }
  }

  static String? eventVoiceClip(String event) {
    switch (event) {
      case 'capture':
        return 'event_capture';
      case 'stack':
        return 'event_stack';
      case 'finish':
        return 'event_finish';
      case 'win':
        return 'event_win';
      case 'lose':
        return 'event_lose';
      default:
        return null;
    }
  }

  static String? emoteVoiceClip(String emoteId) {
    final candidate = 'emote_$emoteId';
    return validVoiceClipIds.contains(candidate) ? candidate : null;
  }

  static String voiceAssetPath(String lang, String clipId) {
    return 'audio/voices/${normalizeVoiceLang(lang)}/$clipId.mp3';
  }

  void play(String kind, {bool haptic = false, bool heavyHaptic = false}) {
    if (haptic && !kIsWeb) {
      try {
        if (heavyHaptic) {
          HapticFeedback.mediumImpact();
        } else {
          HapticFeedback.lightImpact();
        }
      } catch (_) {}
    }

    if (!Shop.instance.getSfxEnabled()) return;

    if (kIsWeb) {
      playWebSfx(kind);
      return;
    }

    _playNativeSfx(kind);
  }

  void playVoice(
    String clipId, {
    String? lang,
    bool ignoreToggle = false,
    bool applyEmoteCooldown = false,
  }) {
    if (!validVoiceClipIds.contains(clipId)) return;
    if (!ignoreToggle && !Shop.instance.getVoiceEnabled()) return;

    final bool isEmoteClip = applyEmoteCooldown || clipId.startsWith('emote_');
    if (isEmoteClip && !ignoreToggle) {
      final now = clock();
      if (_lastEmoteVoiceAt != null &&
          now.difference(_lastEmoteVoiceAt!) < emoteVoiceCooldown) {
        return;
      }
      _lastEmoteVoiceAt = now;
    }

    final effectiveLang = normalizeVoiceLang(lang ?? Shop.instance.getVoiceLang());
    final seq = ++_voicePlaySeq;
    debugVoicePlaybackObserver?.call(effectiveLang, clipId);

    if (kIsWeb) {
      playWebVoice(effectiveLang, clipId);
      return;
    }

    _playNativeVoice(voiceAssetPath(effectiveLang, clipId), seq);
  }

  void playRollVoice(
    int rollValue, {
    String? lang,
    bool ignoreToggle = false,
  }) {
    final clip = rollVoiceClip(rollValue);
    if (clip != null) {
      playVoice(clip, lang: lang, ignoreToggle: ignoreToggle);
    }
  }

  void playEventVoice(
    String event, {
    String? lang,
    bool ignoreToggle = false,
  }) {
    final clip = eventVoiceClip(event);
    if (clip != null) {
      playVoice(clip, lang: lang, ignoreToggle: ignoreToggle);
    }
  }

  void playEmoteVoice(
    String emoteId, {
    String? lang,
    bool ignoreToggle = false,
  }) {
    final clip = emoteVoiceClip(emoteId);
    if (clip != null) {
      playVoice(
        clip,
        lang: lang,
        ignoreToggle: ignoreToggle,
        applyEmoteCooldown: true,
      );
    }
  }

  void stopVoice() {
    _voicePlaySeq++;
    debugVoiceStopObserver?.call();
    if (kIsWeb) {
      stopWebVoice();
      return;
    }
    _stopNativeVoice();
  }

  void _playNativeSfx(String kind) {
    if (_nativeAudioUnavailable) return;
    runZonedGuarded(() async {
      try {
        final bytes =
            _nativeWavCache.putIfAbsent(kind, () => _synthesizeWav(kind));
        _sfxPlayer ??= AudioPlayer();
        await _sfxPlayer!.stop();
        await _sfxPlayer!.play(BytesSource(bytes));
      } on MissingPluginException {
        _nativeAudioUnavailable = true;
      } catch (_) {
        // Safe fallback in headless/test environments without audio backend
      }
    }, (error, _) {
      if (error is MissingPluginException) {
        _nativeAudioUnavailable = true;
      }
    });
  }

  void _playNativeVoice(String assetPath, int seq) {
    if (_nativeAudioUnavailable) return;
    runZonedGuarded(() async {
      try {
        _voicePlayer ??= AudioPlayer();
        await _voicePlayer!.stop();
        if (seq != _voicePlaySeq) return;
        await _voicePlayer!.play(AssetSource(assetPath));
      } on MissingPluginException {
        _nativeAudioUnavailable = true;
      } catch (_) {
        // Safe fallback in headless/test environments without audio backend
      }
    }, (error, _) {
      if (error is MissingPluginException) {
        _nativeAudioUnavailable = true;
      }
    });
  }

  void _stopNativeVoice() {
    if (_nativeAudioUnavailable || _voicePlayer == null) return;
    runZonedGuarded(() async {
      try {
        await _voicePlayer?.stop();
      } on MissingPluginException {
        _nativeAudioUnavailable = true;
      } catch (_) {
        // Safe fallback in headless/test environments without audio backend
      }
    }, (error, _) {
      if (error is MissingPluginException) {
        _nativeAudioUnavailable = true;
      }
    });
  }

  Uint8List _synthesizeWav(String kind) {
    const int sampleRate = 22050;
    final List<_Note> notes;

    switch (kind) {
      case 'throw':
        notes = const [
          _Note(340, 0.00, 0.05, 0.35),
          _Note(480, 0.05, 0.05, 0.30),
          _Note(310, 0.10, 0.05, 0.32),
          _Note(530, 0.15, 0.06, 0.28),
        ];
        break;
      case 'land':
        notes = const [
          _Note(260, 0.00, 0.08, 0.40),
          _Note(390, 0.04, 0.07, 0.28),
        ];
        break;
      case 'hop':
        notes = const [_Note(520, 0.00, 0.06, 0.28)];
        break;
      case 'capture':
        notes = const [
          _Note(523.25, 0.00, 0.10, 0.42),
          _Note(783.99, 0.09, 0.16, 0.45),
        ];
        break;
      case 'stack':
        notes = const [
          _Note(440, 0.00, 0.09, 0.32),
          _Note(554.37, 0.08, 0.13, 0.35),
        ];
        break;
      case 'bonus':
        notes = const [
          _Note(523.25, 0.00, 0.09, 0.38),
          _Note(659.25, 0.08, 0.09, 0.38),
          _Note(783.99, 0.16, 0.10, 0.38),
          _Note(1046.5, 0.24, 0.20, 0.42),
        ];
        break;
      case 'backdo':
        notes = const [
          _Note(410, 0.00, 0.12, 0.30),
          _Note(275, 0.11, 0.18, 0.30),
        ];
        break;
      case 'finish':
        notes = const [
          _Note(587.33, 0.00, 0.10, 0.35),
          _Note(880.0, 0.09, 0.18, 0.40),
        ];
        break;
      case 'win':
        notes = const [
          _Note(523.25, 0.00, 0.12, 0.40),
          _Note(659.25, 0.11, 0.12, 0.40),
          _Note(783.99, 0.22, 0.12, 0.40),
          _Note(1046.5, 0.33, 0.32, 0.45),
        ];
        break;
      case 'lose':
        notes = const [
          _Note(392.0, 0.00, 0.15, 0.32),
          _Note(349.23, 0.14, 0.15, 0.32),
          _Note(293.66, 0.28, 0.28, 0.34),
        ];
        break;
      case 'match':
        notes = const [
          _Note(659.25, 0.00, 0.10, 0.38),
          _Note(880.0, 0.10, 0.10, 0.38),
          _Note(1174.66, 0.20, 0.22, 0.42),
        ];
        break;
      case 'emote':
        notes = const [_Note(680, 0.00, 0.08, 0.30)];
        break;
      case 'gacha_new':
        notes = const [
          _Note(587.33, 0.00, 0.10, 0.38),
          _Note(783.99, 0.09, 0.10, 0.40),
          _Note(987.77, 0.18, 0.11, 0.42),
          _Note(1174.66, 0.27, 0.12, 0.42),
          _Note(1567.98, 0.36, 0.28, 0.44),
        ];
        break;
      case 'gacha_coin':
        notes = const [
          _Note(880.0, 0.00, 0.08, 0.32),
          _Note(1174.66, 0.07, 0.14, 0.34),
        ];
        break;
      default:
        notes = const [_Note(540, 0.00, 0.04, 0.22)];
        break;
    }

    double totalDuration = 0.08;
    for (final n in notes) {
      totalDuration = max(totalDuration, n.start + n.duration + 0.02);
    }

    final int numSamples = (totalDuration * sampleRate).round();
    final Int16List pcm = Int16List(numSamples);

    for (final n in notes) {
      final int startIdx = (n.start * sampleRate).round();
      final int len = (n.duration * sampleRate).round();
      for (int i = 0; i < len && (startIdx + i) < numSamples; i++) {
        final double t = i / sampleRate;
        final double env = sin(pi * (i / len));
        final double sample = sin(2 * pi * n.freq * t) * env * n.amp;
        final int mixed = pcm[startIdx + i] + (sample * 32767).round();
        pcm[startIdx + i] = mixed.clamp(-32767, 32767);
      }
    }

    return _encodePcm16Wav(pcm, sampleRate);
  }

  Uint8List _encodePcm16Wav(Int16List samples, int sampleRate) {
    final int dataBytes = samples.length * 2;
    final ByteData header = ByteData(44 + dataBytes);

    void writeAscii(int offset, String s) {
      for (int i = 0; i < s.length; i++) {
        header.setUint8(offset + i, s.codeUnitAt(i));
      }
    }

    writeAscii(0, 'RIFF');
    header.setUint32(4, 36 + dataBytes, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little); // PCM
    header.setUint16(22, 1, Endian.little); // Mono
    header.setUint32(24, sampleRate, Endian.little);
    header.setUint32(28, sampleRate * 2, Endian.little);
    header.setUint16(32, 2, Endian.little);
    header.setUint16(34, 16, Endian.little);
    writeAscii(36, 'data');
    header.setUint32(40, dataBytes, Endian.little);

    for (int i = 0; i < samples.length; i++) {
      header.setInt16(44 + i * 2, samples[i], Endian.little);
    }

    return header.buffer.asUint8List();
  }
}

class _Note {
  final double freq;
  final double start;
  final double duration;
  final double amp;
  const _Note(this.freq, this.start, this.duration, this.amp);
}
