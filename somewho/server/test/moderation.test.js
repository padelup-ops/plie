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
  first.report({ reporter: 'a', reported: 'x', reportedIp: null, reportedCountry: 'FR', reason: 'spam', transcript: [] });
  assert.equal(first.report({ reporter: 'b', reported: 'x', reportedIp: null, reportedCountry: 'FR', reason: 'spam', transcript: [] }), true);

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
