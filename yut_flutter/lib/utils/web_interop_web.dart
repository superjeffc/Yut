import 'dart:js_interop';
import 'dart:js_interop_unsafe';

JSObject get _window => globalContext;

void playBackgroundMusic() {
  try {
    _window.callMethod('playBackgroundMusic'.toJS);
  } catch (_) {}
}

void pauseBackgroundMusic() {
  try {
    _window.callMethod('pauseBackgroundMusic'.toJS);
  } catch (_) {}
}

void playWebSfx(String kind) {
  try {
    _window.callMethod('playYutSfx'.toJS, kind.toJS);
  } catch (_) {}
}

void playWebVoice(String lang, String clipId) {
  try {
    _window.callMethod('playYutVoice'.toJS, lang.toJS, clipId.toJS);
  } catch (_) {}
}

void stopWebVoice() {
  try {
    _window.callMethod('stopYutVoice'.toJS);
  } catch (_) {}
}

void removeLoader() {
  try {
    _window.callMethod('removeLoader'.toJS);
  } catch (_) {}
}

void openExternalUrl(String url) {
  try {
    _window.callMethod(
      'open'.toJS,
      url.toJS,
      '_blank'.toJS,
      'noopener,noreferrer'.toJS,
    );
  } catch (_) {}
}

void reloadPage() {
  try {
    final loc = _window.getProperty('location'.toJS) as JSObject?;
    loc?.callMethod('reload'.toJS);
  } catch (_) {}
}

String _locationProp(String key, String fallback) {
  try {
    final loc = _window.getProperty('location'.toJS) as JSObject?;
    final val = loc?.getProperty(key.toJS) as JSString?;
    return val?.toDart ?? fallback;
  } catch (_) {
    return fallback;
  }
}

String getWsUrl(String pathAndParams) {
  final protocol = _locationProp('protocol', 'https:');
  final wsProtocol = protocol == "https:" ? "wss:" : "ws:";
  final host = _locationProp('host', 'yut.superjeffc.com');
  return "$wsProtocol//$host$pathAndParams";
}

String getApiBaseUrl() {
  final origin = _locationProp('origin', 'https://yut.superjeffc.com');
  if (origin.startsWith("http://localhost") ||
      origin.startsWith("http://127.0.0.1")) {
    return "https://yut.superjeffc.com";
  }
  return origin;
}

String getShareBaseUrl() {
  final origin = _locationProp('origin', 'https://yut.superjeffc.com');
  if (origin.startsWith("https://")) {
    return origin;
  }
  return "https://yut.superjeffc.com";
}

String getInitialQueryParam(String name) {
  try {
    final res = _window.callMethod('getQueryParam'.toJS, name.toJS) as JSString?;
    return (res?.toDart ?? "").trim();
  } catch (_) {
    return "";
  }
}

void clearUrlQueryParams() {
  try {
    _window.callMethod('clearQueryParams'.toJS);
  } catch (_) {}
}

bool isStandaloneWebApp() {
  try {
    final res = _window.callMethod('isStandaloneApp'.toJS) as JSBoolean?;
    return res?.toDart ?? false;
  } catch (_) {
    return false;
  }
}
