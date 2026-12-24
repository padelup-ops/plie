// FIREPLACE : prépare le modèle 3D de l'iPhone Duo (le modèle acheté, celui des vidéos de Foldly et de Repline)
// pour l'écran extérieur de l'app. On n'en garde que la variante articulée, sans les fonds d'écran d'origine,
// avec des textures allégées et une géométrie quantifiée : le fichier passe de 12 Mo à moins d'un.
//
//   node slim.mjs <duo.glb> <duo-slim.glb> [taille des textures=1024]
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { prune, dedup, quantize, textureCompress } from '@gltf-transform/functions';
import sharp from 'sharp';

const [, , input, output, size = '1024'] = process.argv;
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const doc = await io.read(input);
const root = doc.getRoot();
for (const node of root.listScenes()[0].listChildren()) {
  if (node.getName() !== 'Armature') { node.traverse((n) => { if (n !== node) n.dispose(); }); node.dispose(); }
}
for (const anim of root.listAnimations()) { if (anim.getName() !== 'ArmatureAction') anim.dispose(); }
// Les deux écrans reçoivent leur image dans l'app : leurs fonds d'écran d'origine ne servent pas.
for (const material of root.listMaterials()) {
  if (material.getName().startsWith('screen')) { material.setEmissiveTexture(null); material.setBaseColorTexture(null); }
}
// keepAttributes : sans leur image d'origine, les écrans perdraient sinon les coordonnées qui servent à poser la nôtre.
await doc.transform(prune({ keepAttributes: true }), dedup(), quantize(),
  // En JPEG : lu partout, sans extension à demander au chargeur (aucune de ces textures n'a de transparence).
  textureCompress({ encoder: sharp, targetFormat: 'jpeg', resize: [Number(size), Number(size)], quality: 90 }));
for (const m of root.listMaterials()) console.log('matière', m.getName(), m.getAlphaMode(), m.getBaseColorTexture() ? 'couleur ' + m.getBaseColorTexture().getMimeType() : 'sans image');
for (const t of root.listTextures()) console.log('texture', t.getName(), t.getSize().join('x'), Math.round(t.getImage().byteLength / 1024) + ' ko');
await io.write(output, doc);
