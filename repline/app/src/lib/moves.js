// Which exercises have a drawing of the movement, and where its two frames are.
//
// The drawings are Everkinetic's (created by Greg Priday, CC BY-SA 4.0, credited in Settings and in
// NOTICE.md): two per exercise, the start and the end of the movement, which the app alternates.
// moves.json is written by tools/moves.py from a table made by hand, one exercise at a time. An
// exercise that is not in it keeps the muscle figure: no near match is ever guessed here, because
// a drawing of the wrong movement teaches the wrong movement.
import MOVES from './moves.json'

// The catalogue files the same exercise under a second name when only the model or the camera
// changes; the movement drawn is the same.
const SAME = / \((?:male|female|side pov|back pov)\)$/
const BASE = (import.meta.env && import.meta.env.BASE_URL) || './'

/** { id, a, b } for an exercise of the built-in catalogue that has a drawing, or null. */
export function moveOf(ex) {
  if (!ex || ex.custom || typeof ex.n !== 'string') return null
  const id = MOVES[ex.n.toLowerCase().replace(SAME, '').trim()]
  return id ? { id, a: `${BASE}moves/${id}a.svg`, b: `${BASE}moves/${id}b.svg` } : null
}

export const MOVE_COUNT = Object.keys(MOVES).length
