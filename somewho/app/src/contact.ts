import { useEffect, useState } from 'react';
import { HTTP_URL } from './config';

let known: string | null = null;
let pending: Promise<string | null> | null = null;

/** The address people write to. The server gives it, so it is set in one place and never ships in the app. */
export function loadContact(): Promise<string | null> {
  if (known) return Promise.resolve(known);
  pending ??= fetch(`${HTTP_URL}/about`)
    .then((res) => res.json())
    .then((body) => (known = typeof body?.contact === 'string' && body.contact.includes('@') ? body.contact : null))
    .catch(() => null)
    .finally(() => {
      pending = null;
    });
  return pending;
}

/** The contact address, as soon as it is known; null until then, or when the server cannot be reached. */
export function useContact(wanted = true): string | null {
  const [contact, setContact] = useState(known);
  useEffect(() => {
    let alive = true;
    if (wanted && !contact) loadContact().then((c) => alive && c && setContact(c));
    return () => {
      alive = false;
    };
  }, [wanted, contact]);
  return contact;
}
