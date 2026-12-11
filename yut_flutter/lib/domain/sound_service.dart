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

  final Map<String, Uint8List> _nativeWavCache = {};
  AudioPlayer? _sfxPlayer;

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

  Future<void> _playNativeSfx(String kind) async {
    try {
      final bytes = _nativeWavCache.putIfAbsent(kind, () => _synthesizeWav(kind));
      _sfxPlayer ??= AudioPlayer();
      await _sfxPlayer!.stop();
      await _sfxPlayer!.play(BytesSource(bytes));
    } catch (_) {
      // Safe fallback in headless/test environments without audio backend
    }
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
