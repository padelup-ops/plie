// node render.js DOSSIER PARAMS.json tout | instant…
const { chromium } = require('playwright');
const http = require('http'), path = require('path'), fs = require('fs');
const FPS = 30;
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.json': 'application/json', '.jpg': 'image/jpeg', '.png': 'image/png', '.ttf': 'font/ttf' };
(async () => {
  const [folder, paramsFile, ...args] = process.argv.slice(2);
  const params = JSON.parse(fs.readFileSync(paramsFile, 'utf8'));
  const times = args[0] === 'tout' ? Array.from({ length: Math.round(params.total * FPS) }, (_, i) => i / FPS) : args.map(Number);
  fs.mkdirSync(folder, { recursive: true });
  const server = http.createServer((req, res) => {
    const file = path.join(__dirname, decodeURIComponent(req.url.split('?')[0]));
    if (!file.startsWith(__dirname) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) { res.writeHead(404); res.end(); return; }
    res.writeHead(200, { 'Content-Type': TYPES[path.extname(file)] || 'application/octet-stream' }); fs.createReadStream(file).pipe(res);
  }).listen(0, '127.0.0.1');
  await new Promise(r => server.on('listening', r));
  const browser = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const page = await browser.newPage({ viewport: { width: 1920, height: 1080 } });
  const errors = []; page.on('pageerror', e => errors.push(e.message)); page.on('console', m => { if (m.type() === 'error') errors.push(m.text()); });
  await page.addInitScript(p => { window.EXP = p; }, params);
  await page.goto(`http://127.0.0.1:${server.address().port}/film.html`);
  await page.waitForFunction('window.ready === true', null, { timeout: 60000 }).catch(() => { console.error('page pas prête', errors.join(' | ')); process.exit(1); });
  for (let i = 0; i < times.length; i++) {
    await page.evaluate(t => window.seek(t), times[i]);
    const name = args[0] === 'tout' ? 'f' + String(i).padStart(5, '0') : 't' + times[i].toFixed(2);
    await page.screenshot({ path: path.join(folder, name + '.jpg'), type: 'jpeg', quality: 92 });
  }
  if (errors.length) console.error('erreurs de la page :', errors.slice(0, 5).join(' | '));
  await browser.close(); server.close();
})();
