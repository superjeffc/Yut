import 'package:url_launcher/url_launcher.dart';
import 'package:audioplayers/audioplayers.dart';

AudioPlayer? _bgPlayer;

void playBackgroundMusic() async {
  try {
    if (_bgPlayer == null) {
      _bgPlayer = AudioPlayer();
      await _bgPlayer!.setReleaseMode(ReleaseMode.loop);
      await _bgPlayer!.play(AssetSource('audio/song.mp3'));
    } else {
      await _bgPlayer!.resume();
    }
  } catch (_) {}
}

void pauseBackgroundMusic() async {
  try {
    await _bgPlayer?.pause();
  } catch (_) {}
}

void playWebSfx(String kind) {
  // Handled by SoundService on native platforms via synthesized PCM WAV BytesSource
}

void playWebVoice(String lang, String clipId) {
  // Handled by SoundService on native platforms via dedicated AudioPlayer
}

void stopWebVoice() {
  // Handled by SoundService on native platforms via dedicated AudioPlayer
}

void removeLoader() {}

void openExternalUrl(String url) async {
  try {
    final uri = Uri.parse(url);
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched) {
      await launchUrl(uri, mode: LaunchMode.platformDefault);
    }
  } catch (_) {}
}

void reloadPage() {}

String getWsUrl(String pathAndParams) {
  return "wss://yut-game.pages.dev$pathAndParams";
}

String getApiBaseUrl() {
  return "https://yut-game.pages.dev";
}

String getShareBaseUrl() {
  return "https://yut.superjeffc.com";
}

String getInitialQueryParam(String name) => "";

void clearUrlQueryParams() {}

bool isStandaloneWebApp() => true;
