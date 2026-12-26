// Le catalogue complet des exercices, assemblé par zone du corps.
import { PUSH } from './exercises/push.js';
import { PULL } from './exercises/pull.js';
import { LEGS } from './exercises/legs.js';
import { CORE } from './exercises/core.js';

export const EXERCISES = [...PUSH, ...PULL, ...LEGS, ...CORE];
