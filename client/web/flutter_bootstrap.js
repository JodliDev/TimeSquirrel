{{flutter_js}}
{{flutter_build_config}}

// Same as Flutter's default bootstrap script, but without `serviceWorkerSettings`:
// Flutter's own (deprecated) service worker only unregisters itself and would replace `sw.js`,
// which makes the app available offline (see `workbox/generate-sw.cjs`).
_flutter.loader.load();
