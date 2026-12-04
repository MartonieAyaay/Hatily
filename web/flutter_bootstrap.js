{{flutter_js}}
{{flutter_build_config}}

// No service worker: it kept serving old versions of the app after updates.
// Also remove one left behind by earlier builds, and its cached files.
if ('serviceWorker' in navigator) {
  navigator.serviceWorker.getRegistrations().then((rs) => rs.forEach((r) => r.unregister()));
}
if (window.caches) {
  caches.keys().then((keys) => keys.forEach((k) => caches.delete(k)));
}

// Give main.dart.js a new address on every build so browsers never reuse
// an old copy from their cache.
for (const build of _flutter.buildConfig.builds) {
  if (build.mainJsPath) build.mainJsPath += '?v=' + {{flutter_service_worker_version}};
}

_flutter.loader.load();
