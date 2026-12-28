// Répartit des tâches sur les cœurs : chaque tâche est { file, data }.
import { Worker } from 'node:worker_threads';
import { cpus } from 'node:os';

export async function pool(file, jobs, onDone, size = cpus().length) {
  const out = new Array(jobs.length);
  let next = 0;
  await Promise.all(Array.from({ length: Math.min(size, jobs.length) }, async () => {
    while (next < jobs.length) {
      const i = next++;
      out[i] = await new Promise((ok, ko) => {
        const w = new Worker(file, { workerData: jobs[i] });
        w.once('message', ok);
        w.once('error', ko);
      });
      onDone?.(out[i], i);
    }
  }));
  return out;
}
