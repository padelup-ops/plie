// node rendu.cjs <dossier> <de> <à> <pas> [parts] : photographie le film image par image (60 par seconde).
const {chromium}=require('playwright'),http=require('http'),fs=require('fs'),path=require('path');
const [out,from,to,stepN,parts=4]=[process.argv[2],...process.argv.slice(3).map(Number)];
(async()=>{fs.mkdirSync(out,{recursive:true});const srv=http.createServer((q,r)=>{const f=path.join(__dirname,decodeURIComponent(q.url.split('?')[0]));fs.readFile(f,(e,d)=>{if(e){r.writeHead(404);r.end();return}r.writeHead(200,{'content-type':{'.html':'text/html','.svg':'image/svg+xml','.jpg':'image/jpeg','.png':'image/png','.woff2':'font/woff2'}[path.extname(f)]||'text/plain'});r.end(d)})}).listen(0);
const port=srv.address().port,b=await chromium.launch();let next=from;const t0=Date.now();
await Promise.all(Array.from({length:parts},async()=>{const p=await b.newPage({viewport:{width:1080,height:1920}});p.on('pageerror',e=>console.log('ERREUR',e.message));await p.goto(`http://localhost:${port}/film.html`);await p.evaluate(()=>window.ready);
 while(next<to){const n=next;next+=stepN;await p.evaluate(t=>window.show(t),n/60);await p.screenshot({path:`${out}/${String(n).padStart(5,'0')}.jpg`,type:'jpeg',quality:94})}}));
console.log('fait en',((Date.now()-t0)/1000).toFixed(1),'s');await b.close();srv.close()})();
