// Quels disques mettre de chaque côté de la barre pour une charge donnée.
// Barre olympique de 20 kg par défaut ; disques aux couleurs habituelles des salles.

export const PLATES = [
  { kg: 25, color: 'red' }, { kg: 20, color: 'blue' }, { kg: 15, color: 'yellow' }, { kg: 10, color: 'green' },
  { kg: 5, color: 'white' }, { kg: 2.5, color: 'black' }, { kg: 1.25, color: 'silver' }
];

// Renvoie { perSide: [{ kg, color, n }], rest } ; rest = ce qui ne peut pas être chargé avec ces disques.
// null si la charge est inférieure à la barre.
export function platesFor(total, bar = 20) {
  if (!(total >= bar)) return null;
  let side = Math.round(((total - bar) / 2) * 100) / 100;
  const perSide = [];
  for (const p of PLATES) {
    const n = Math.floor((side + 1e-9) / p.kg);
    if (n > 0) { perSide.push({ ...p, n }); side = Math.round((side - n * p.kg) * 100) / 100; }
  }
  return { perSide, rest: side * 2 };
}
