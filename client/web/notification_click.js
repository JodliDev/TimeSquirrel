// Imported by the service worker `sw.js` (see `workbox/generate-sw.cjs`):
// a click on a notification (the reminder of a task, see `lib/task_reminders/web/web_notifications_web.dart`)
// brings an open window of the app to the front, or opens the app.
self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  event.waitUntil((async () => {
    const windows = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
    const app = windows.find((client) => new URL(client.url).pathname.startsWith('/app') && 'focus' in client);
    if (app) {
      await app.focus();
    } else {
      await self.clients.openWindow('/app');
    }
  })());
});
