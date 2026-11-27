import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import { createInterface } from 'node:readline';

const snapshotCache = new Map();

async function sessionFiles(dir, files) {
  let entries;
  try {
    entries = await fs.promises.readdir(dir, { withFileTypes: true });
  } catch (error) {
    if (error.code === 'ENOENT') return;
    throw error;
  }
  for (const entry of entries) {
    const file = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      await sessionFiles(file, files);
    } else if (entry.isFile() && entry.name.endsWith('.jsonl')) {
      try {
        const { mtimeMs, size } = await fs.promises.stat(file);
        files.push({ file, mtimeMs, size });
      } catch (error) {
        if (error.code !== 'ENOENT') throw error;
      }
    }
  }
}

async function latestSnapshot(file) {
  const input = fs.createReadStream(file, { encoding: 'utf8' });
  const lines = createInterface({ input, crlfDelay: Infinity });
  let snapshot = null;
  let snapshotTs = -Infinity;
  try {
    for await (const line of lines) {
      let event;
      try {
        event = JSON.parse(line);
      } catch {
        continue;
      }
      if (event?.type === 'event_msg' && event.payload?.type === 'token_count' &&
          event.payload.rate_limits) {
        const timestamp = Date.parse(event.timestamp);
        const candidateTs = Number.isFinite(timestamp) ? timestamp : -Infinity;
        if (candidateTs >= snapshotTs) {
          snapshot = event;
          snapshotTs = candidateTs;
        }
      }
    }
    return { snapshot, snapshotTs };
  } catch (error) {
    if (error.code === 'ENOENT') return { snapshot: null, snapshotTs: -Infinity };
    throw error;
  } finally {
    lines.close();
    input.destroy();
  }
}

function rateWindow(window) {
  if (!window) return null;
  const used = window.used_percent;
  const resetsAt = Number.isFinite(window.resets_at) ? window.resets_at * 1000 : null;
  return {
    windowMinutes: window.window_minutes ?? null,
    usedPercent: Number.isFinite(used) ? used : null,
    remainingPercent: Number.isFinite(used)
      ? Math.max(0, Math.min(100, Number((100 - used).toFixed(1))))
      : null,
    resetsAt,
    isExpired: resetsAt !== null && Date.now() >= resetsAt,
  };
}

export async function getCodexStatus() {
  const empty = {
    status: 'no_data', error: null, planType: null, snapshotAt: null,
    sourceFile: null, primary: null, secondary: null, credits: null,
  };
  try {
    const files = [];
    for (const folder of ['sessions', 'archived_sessions']) {
      await sessionFiles(path.join(os.homedir(), '.codex', folder), files);
    }
    const liveFiles = new Set(files.map(({ file }) => file));
    for (const file of snapshotCache.keys()) {
      if (!liveFiles.has(file)) snapshotCache.delete(file);
    }
    files.sort((a, b) => b.mtimeMs - a.mtimeMs);

    let best;
    for (const { file, mtimeMs, size } of files) {
      if (best && mtimeMs < best.snapshotTs - 60_000) break;
      const key = mtimeMs + ':' + size;
      let cached = snapshotCache.get(file);
      if (cached?.key !== key) {
        cached = { key, ...await latestSnapshot(file) };
        snapshotCache.set(file, cached);
      }
      if (cached.snapshot && (!best || cached.snapshotTs > best.snapshotTs)) {
        best = { ...cached, file };
      }
    }
    if (!best) return empty;

    const limits = best.snapshot.payload.rate_limits;
    const credits = limits.credits;
    return {
      status: 'ok',
      error: null,
      planType: limits.plan_type ?? null,
      snapshotAt: Number.isFinite(best.snapshotTs) ? best.snapshotTs : null,
      sourceFile: path.basename(best.file),
      primary: rateWindow(limits.primary),
      secondary: rateWindow(limits.secondary),
      credits: credits ? {
        hasCredits: credits.has_credits ?? false,
        unlimited: credits.unlimited ?? false,
        balance: credits.balance == null ? null : String(credits.balance),
      } : null,
    };
  } catch {
    return { ...empty, status: 'error', error: 'Unable to read Codex sessions.' };
  }
}
