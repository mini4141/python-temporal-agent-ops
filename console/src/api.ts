export type Result = { step: string; output: Record<string, unknown>; attempt: number; worker: string; at: string };
export type Task = {
  id: number; title: string; items: string[]; status: string; workflow_id: string;
  summary: string; notified_at: string | null; created_at: string; results: Result[];
};
export type Audit = { id: number; table: string; op: string; row: Record<string, unknown>; lsn: string; at: string };
export type Export = { id: number; status: string; rows: number; created_at: string };

const BASE = '/api';

async function req<T>(path: string, init?: RequestInit): Promise<T> {
  const r = await fetch(BASE + path, { headers: { 'Content-Type': 'application/json' }, ...init });
  if (!r.ok) throw new Error(`${r.status} ${path}`);
  return r.json() as Promise<T>;
}

export const api = {
  tasks: () => req<Task[]>('/tasks'),
  createTask: (title: string, items: string[]) => req<Task>('/tasks', { method: 'POST', body: JSON.stringify({ title, items }) }),
  audit: (id: number) => req<Audit[]>(`/tasks/${id}/audit`),
  exports: () => req<Export[]>('/exports'),
  createExport: () => req<Export>('/exports', { method: 'POST' }),
  exportUrl: (id: number) => `${BASE}/exports/${id}?download=1`,
};
