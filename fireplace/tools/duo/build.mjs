// FIREPLACE : fabrique les deux fichiers de l'écran extérieur, dans Fireplace/Web.
//
//   cover.js   cover.src.js et three.js réunis en un seul script (pas de modules : la page est lue depuis un fichier)
//   duo.js     le modèle 3D de l'iPhone Duo, allégé par slim.mjs, écrit en base64 dans une variable
//
// Le modèle d'origine n'est pas dans main (12 Mo) : il vit sur la branche ci-foldboard-video-src.
//
//   cd fireplace/tools/duo && npm install
//   git show origin/ci-foldboard-video-src:duo.glb > /tmp/duo.glb
//   node slim.mjs /tmp/duo.glb /tmp/duo-slim.glb
//   node build.mjs /tmp/duo-slim.glb
import { build } from 'esbuild';
import { readFileSync, writeFileSync, statSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const web = join(here, '..', '..', 'Fireplace', 'Web');
const model = process.argv[2];

await build({
  entryPoints: [join(here, 'cover.src.js')], outfile: join(web, 'cover.js'),
  bundle: true, minify: true, format: 'iife', target: ['safari16'], legalComments: 'none',
  banner: { js: `// Fabriqué par fireplace/tools/duo/build.mjs à partir de cover.src.js et de three.js. Ne pas modifier ici.
//
// three.js — Copyright © 2010-2024 three.js authors — MIT License
// Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated
// documentation files (the "Software"), to deal in the Software without restriction, including without limitation
// the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and
// to permit persons to whom the Software is furnished to do so, subject to the following conditions: The above
// copyright notice and this permission notice shall be included in all copies or substantial portions of the
// Software. THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT
// LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT
// SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION
// OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
// DEALINGS IN THE SOFTWARE.` },
});
console.log('cover.js', Math.round(statSync(join(web, 'cover.js')).size / 1024), 'ko');
if (model) {
  const data = readFileSync(model).toString('base64');
  writeFileSync(join(web, 'duo.js'),
    '// Le modèle 3D de l\'iPhone Duo (allégé par fireplace/tools/duo/slim.mjs), en base64. Ne pas modifier ici.\n' +
    'window.DUO_MODEL = "' + data + '";\n');
  console.log('duo.js', Math.round(statSync(join(web, 'duo.js')).size / 1024), 'ko');
}
