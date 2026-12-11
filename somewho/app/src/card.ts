/** What someone may say they are into on their card. The server knows the same list. */
export const TAGS = ['music', 'films', 'books', 'games', 'sport', 'travel', 'food', 'art', 'tech', 'nature', 'languages', 'humor'] as const;
export type Tag = (typeof TAGS)[number];

export const TAG_EMOJI: Record<Tag, string> = {
  music: '🎵',
  films: '🎬',
  books: '📚',
  games: '🎮',
  sport: '⚽',
  travel: '✈️',
  food: '🍜',
  art: '🎨',
  tech: '💻',
  nature: '🌿',
  languages: '🗣️',
  humor: '😄',
};

/**
 * The card others are shown before a chat: a name the person chose and what they are into.
 * Their country is added by the server.
 */
export type Card = { name: string; tags: Tag[] };

export const NAME_MIN = 2;
export const NAME_MAX = 16;
export const MAX_TAGS = 3;

export const tidyName = (text: string) => text.replace(/\s+/g, ' ').trim();

/** Whether a name can go on a card. The server checks again, and also refuses links and insults. */
export function nameOk(text: string): boolean {
  const name = tidyName(text);
  const length = [...name].length;
  return length >= NAME_MIN && length <= NAME_MAX && !/[@<>/\\]|\d{4}/.test(name);
}

export function parseTags(list: unknown): Tag[] {
  if (!Array.isArray(list)) return [];
  return TAGS.filter((tag) => list.includes(tag)).slice(0, MAX_TAGS);
}

/** A card read from storage or from the server, or null when it is not one. */
export function parseCard(value: unknown): Card | null {
  const card = value as { name?: unknown; tags?: unknown } | null;
  if (!card || typeof card.name !== 'string' || !nameOk(card.name)) return null;
  return { name: tidyName(card.name), tags: parseTags(card.tags) };
}
