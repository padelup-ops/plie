import { loadConfig } from './config.js';
import { createApp } from './app.js';

const config = loadConfig();
const app = createApp(config);

app.server.listen(config.port, () => {
  console.log(`[dearwho] listening on :${config.port}, data in ${config.dataDir}`);
  if (!app.pusher.enabled) console.warn('[dearwho] APNS_KEY is not set: notifications are off.');
});

function shutdown() {
  app.close().then(() => process.exit(0));
  setTimeout(() => process.exit(0), 3_000).unref();
}
process.on('SIGTERM', shutdown);
process.on('SIGINT', shutdown);
