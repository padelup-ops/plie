// Écrit une solution de façon compacte : [écart de ticks, x × 10, force × 10, ...]
export const pack = (moves) => { let t = 0; return moves.flatMap(([k, x, s]) => { const d = k - t; t = k; return [d, Math.round(x * 10), Math.round(s * 10)]; }); };
