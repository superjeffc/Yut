{{flutter_js}}
{{flutter_build_config}}

(function() {
  var ver = {{flutter_service_worker_version}};
  if (ver && _flutter && _flutter.buildConfig && Array.isArray(_flutter.buildConfig.builds)) {
    for (var i = 0; i < _flutter.buildConfig.builds.length; i++) {
      var b = _flutter.buildConfig.builds[i];
      if (b && b.mainJsPath && b.mainJsPath.indexOf('?') === -1) {
        b.mainJsPath = b.mainJsPath + '?v=' + encodeURIComponent(ver);
      }
    }
  }
  _flutter.loader.load({
    serviceWorkerSettings: {
      serviceWorkerVersion: ver
    }
  });
})();
