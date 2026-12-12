// Generates `sw.js`, the service worker that makes the web app available offline, with Workbox.
// Run it after `flutter build web --web-content-hash`: `node generate-sw.cjs <output folder of the build>`
// `sw.js` is registered by `web/index.html`. Files are served from the cache first; when a new build is deployed,
// the browser notices the changed `sw.js`, downloads the new files in the background and uses them on the next start.
//
// Assumes the app is built with the default base href `/` and its `index.html` is served at `/app`.
// `/` (and `/index.html`) is the homepage, served from the same origin (see `server/src/app.module.ts`),
// so only the files of the app are handled, everything else is left to the network.

const path = require('node:path');
const { generateSW } = require('workbox-build');

const outputDir = process.argv[2];
if (!outputDir) {
  console.error('Usage: node generate-sw.cjs <output folder of flutter build web>');
  process.exit(64);
}

generateSW({
  globDirectory: outputDir,
  globPatterns: ['**/*'],
  globIgnores: [
    // Files the app never requests
    'version.json',
    'precache_manifest.json',
    'worker.dart', // Source of `drift_worker.js`
    'flutter_service_worker.js', // Flutter's deprecated service worker, see `web/flutter_bootstrap.js`
    '**/*.{map,symbols}',
    // Service workers can not be served by a service worker (and the notifications plugin is not used on web,
    // since it would replace `sw.js` with its own service worker; `notification_click.js` handles notifications instead)
    'assets/packages/flutter_local_notifications_web/**',
    // CanvasKit variants that are only used by `--wasm` builds or with `preferWebParagraph`. Of the remaining two,
    // `canvaskit/chromium/` is used by Chromium based browsers and `canvaskit/` by all others
    'canvaskit/{skwasm,skwasm_heavy,wimp}.*',
    'canvaskit/webparagraph/**',
  ],
  // `index.html` is served at `/app`, `/index.html` would be the homepage
  manifestTransforms: [async (entries) => ({
    manifest: entries.map((entry) => entry.url === 'index.html' ? { ...entry, url: '/app' } : entry),
    warnings: [],
  })],
  navigateFallback: '/app',
  // Matched against the path and the query (e.g. `/app?notification_id=...`)
  navigateFallbackAllowlist: [/^\/app([/?#]|$)/],
  // Files with Flutter's content hash in their name (`--web-content-hash`) need no revision
  dontCacheBustURLsMatching: /\.[0-9a-f]{8}\./,
  // main.dart.js and canvaskit.wasm are larger than the default of 2 MB
  maximumFileSizeToCacheInBytes: 10 * 1024 * 1024,
  cacheId: 'timesquirrel-app',
  cleanupOutdatedCaches: true,
  // An open app keeps running with the files it already loaded, the new version is used on its next start
  skipWaiting: true,
  clientsClaim: true,
  inlineWorkboxRuntime: true,
  // Handles clicks on the notifications of task reminders
  importScripts: ['notification_click.js'],
  sourcemap: false,
  swDest: path.join(outputDir, 'sw.js'),
}).then(({ count, size, warnings }) => {
  warnings.forEach((warning) => console.warn(warning));
  console.log(`Wrote sw.js, precaching ${count} files (${(size / 1024 / 1024).toFixed(1)} MB)`);
}).catch((error) => {
  console.error(error);
  process.exit(1);
});
