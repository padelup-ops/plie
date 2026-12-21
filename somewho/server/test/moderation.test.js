import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { createModeration } from '../src/moderation.js';

test('a block and a ban are still there after a restart', () => {
  const dataDir = fs.mkdtempSync(path.join(os.tmpdir(), 'somewho-mod-'));
  const config = { dataDir, reportRetentionDays: 90, blockMs: 3600_000, banMs: 3600_000, reportBanThreshold: 2, reportWindowMs: 3600_000 };
  const first = createModeration(config, { error() {} });
  assert.equal(first.report({ reporter: 'a', reported: 'x', reportedIp: null, reportedCountry: 'FR', reason: 'spam', transcript: [] }), 0);
  // The second reporter reaches the threshold: the report says until when the person is kept out.
  assert.ok(first.report({ reporter: 'b', reported: 'x', reportedIp: null, reportedCountry: 'FR', reason: 'spam', transcript: [] }) > Date.now());

  const second = createModeration(config, { error() {} });
  assert.equal(second.isBlocked('x', 'a'), true);
  assert.equal(second.isBlocked('a', 'c'), false);
  assert.ok(second.bannedUntil('x') > Date.now());
  fs.rmSync(dataDir, { recursive: true, force: true });
});

test('reports older than the retention period are deleted, the others kept', () => {
  const dataDir = fs.mkdtempSync(path.join(os.tmpdir(), 'somewho-mod-'));
  const file = path.join(dataDir, 'reports.jsonl');
  const day = 24 * 3600_000;
  const now = Date.parse('2026-12-10T12:00:00Z');
  const entry = (daysAgo, reason) => JSON.stringify({ at: new Date(now - daysAgo * day).toISOString(), reason });
  fs.writeFileSync(file, [entry(120, 'old'), entry(91, 'just too old'), entry(89, 'recent'), 'not json', entry(0, 'today')].join('\n') + '\n');

  const moderation = createModeration({ dataDir, reportRetentionDays: 90 }, { error() {} });
  assert.equal(moderation.purgeReports(now), 3);
  const kept = fs.readFileSync(file, 'utf8').trim().split('\n').map((l) => JSON.parse(l).reason);
  assert.deepEqual(kept, ['recent', 'today']);
  assert.equal(moderation.purgeReports(now), 0);
  fs.rmSync(dataDir, { recursive: true, force: true });
});

const settings = (dataDir) => ({
  dataDir, reportRetentionDays: 90, blockMs: 3600_000, banMs: 3600_000, reportBanThreshold: 3, reportWindowMs: 24 * 3600_000,
  minorHoldMs: 72 * 3600_000, minorBanMs: 365 * 24 * 3600_000, minorHoldsPerReporter: 2,
});
const about = (reporter, reported, reason) => ({ reporter, reported, reportedIp: null, reportedCountry: 'FR', reportedName: 'Nom', reason, transcript: [] });

test('one report about a minor takes the person out until the moderator decides; other reasons do not', () => {
  const dataDir = fs.mkdtempSync(path.join(os.tmpdir(), 'somewho-mod-'));
  const moderation = createModeration(settings(dataDir), { error() {} });
  assert.equal(moderation.report(about('a', 'x', 'sexual')), 0);
  assert.equal(moderation.bannedUntil('x'), 0);

  const until = moderation.report(about('a', 'y', 'minor'));
  assert.ok(until > Date.now() + 71 * 3600_000 && until <= Date.now() + 72 * 3600_000);
  assert.equal(moderation.banReason('y'), 'review');
  const [entry] = moderation.listReports();
  assert.equal(entry.held, true);
  assert.equal(entry.outWhy, 'review');
  assert.match(entry.id, /^[0-9a-f]{16}$/);

  // The hold and its reason are still there after a restart.
  const restarted = createModeration(settings(dataDir), { error() {} });
  assert.equal(restarted.banReason('y'), 'review');
  fs.rmSync(dataDir, { recursive: true, force: true });
});

test('nobody can empty the app with false reports about minors: two holds a day per reporter', () => {
  const dataDir = fs.mkdtempSync(path.join(os.tmpdir(), 'somewho-mod-'));
  const moderation = createModeration(settings(dataDir), { error() {} });
  assert.ok(moderation.report(about('troll', 'p1', 'minor')) > 0);
  assert.ok(moderation.report(about('troll', 'p2', 'minor')) > 0);
  assert.equal(moderation.report(about('troll', 'p3', 'minor')), 0);
  assert.equal(moderation.bannedUntil('p3'), 0);
  assert.equal(moderation.listReports()[0].held, false);
  // Someone else's report still counts.
  assert.ok(moderation.report(about('honest', 'p3', 'minor')) > 0);
  fs.rmSync(dataDir, { recursive: true, force: true });
});

test('someone who wrote they are under 18 is kept out for a year, with only that message on file', () => {
  const dataDir = fs.mkdtempSync(path.join(os.tmpdir(), 'somewho-mod-'));
  const moderation = createModeration(settings(dataDir), { error() {} });
  const until = moderation.minorStated({ device: 'kid', country: 'FR', name: 'Léo', message: "j'ai 15 ans" });
  assert.ok(until > Date.now() + 364 * 24 * 3600_000);
  assert.equal(moderation.banReason('kid'), 'age');
  const [entry] = moderation.listReports();
  assert.equal(entry.reason, 'age');
  assert.deepEqual(entry.transcript, [{ from: 'reported', m: "j'ai 15 ans" }]);
  fs.rmSync(dataDir, { recursive: true, force: true });
});

test('the moderator bans for good or lifts the suspension, and the decision is kept', () => {
  const dataDir = fs.mkdtempSync(path.join(os.tmpdir(), 'somewho-mod-'));
  const moderation = createModeration(settings(dataDir), { error() {} });
  moderation.report(about('a', 'adult', 'minor'));
  moderation.minorStated({ device: 'misread', country: 'FR', name: 'Zoé', message: "j'ai 15 ans" });
  const [misread, adult] = moderation.listReports();

  assert.equal(moderation.decide('no-such-report', 'ban'), null);
  assert.equal(moderation.decide(adult.id, 'delete'), null);

  // Lifted: the person can come back at once.
  assert.deepEqual(moderation.decide(misread.id, 'lift'), { device: 'misread', until: 0 });
  assert.equal(moderation.bannedUntil('misread'), 0);
  // Banned: for good, whatever the hold was.
  const banned = moderation.decide(adult.id, 'ban');
  assert.equal(banned.device, 'adult');
  assert.ok(banned.until > Date.now() + 50 * 365 * 24 * 3600_000);
  assert.equal(moderation.banReason('adult'), 'mod');

  const after = createModeration(settings(dataDir), { error() {} });
  const [first, second] = after.listReports();
  assert.equal(first.decision.action, 'lift');
  assert.equal(second.decision.action, 'ban');
  assert.equal(after.banReason('adult'), 'mod');
  assert.equal(after.bannedUntil('misread'), 0);
  fs.rmSync(dataDir, { recursive: true, force: true });
});

test('a report written before reports had an id can still be decided on', () => {
  const dataDir = fs.mkdtempSync(path.join(os.tmpdir(), 'somewho-mod-'));
  fs.writeFileSync(path.join(dataDir, 'reports.jsonl'), JSON.stringify({ at: new Date().toISOString(), reason: 'sexual', reporter: 'a', reported: 'old', strikes: 1, banned: false, transcript: [] }) + '\n');
  const moderation = createModeration(settings(dataDir), { error() {} });
  const [entry] = moderation.listReports();
  assert.match(entry.id, /^[0-9a-f]{16}$/);
  assert.equal(moderation.decide(entry.id, 'ban').device, 'old');
  assert.equal(moderation.banReason('old'), 'mod');
  fs.rmSync(dataDir, { recursive: true, force: true });
});

test('the blocklist refuses abuse in every script and leaves ordinary sentences alone', async () => {
  const { createFilter: chatFilter } = await import('../src/moderation.js');
  const { createFilter: letterFilter } = await import('../src/letters/filter.js');
  const chat = chatFilter({ allowLinks: false });
  const letter = letterFilter();
  // Whole words, longer forms ("fuck*"), letters held down, digits for letters, a mark at the end.
  for (const text of ['fuck you', 'FUUUUCK', 'you are a b1tch', 'kys!', 'send nudes', 'sale pute', 'hijo de puta',
    'fick dich', 'vaffanculo!!', 'иди нахуй', 'siktir git', 'كس امك', 'तू चूतिया है', '操你妈', '死ね', '씨발놈아']) {
    assert.equal(chat(text), 'term', text);
    assert.equal(letter(text), 'term', text);
  }
  // Words that only look like one of them, or mean something ordinary in another language of the app.
  for (const text of ['hello!', 'je suis en retard', 'ele pede ajuda', 'I got it', 'send me a pic', 'ガイジンです',
    '보지 마세요', 'требуется помощь', 'what a shit day', 'putain de merde', 'unique', 'Scunthorpe', 'fickle weather',
    'el color negro', 'लंडन', 'دخول', 'cumulative']) {
    assert.equal(chat(text), null, text);
    assert.equal(letter(text), null, text);
  }
});
