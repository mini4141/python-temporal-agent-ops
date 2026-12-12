import type { Task } from './api';

export const STEPS = ['plan', 'fetch', 'summarise', 'store', 'notify'];

export function TaskList({ tasks, selected, onSelect }: { tasks: Task[]; selected?: number; onSelect: (id: number) => void }) {
  if (!tasks.length) return <p>No tasks yet.</p>;
  return (
    <table className="tasks">
      <thead><tr><th>#</th><th>Title</th><th>Items</th><th>Steps</th><th>Status</th><th>Workflow</th></tr></thead>
      <tbody>
        {tasks.map((t) => {
          const done = new Set(t.results.map((r) => r.step));
          return (
            <tr key={t.id} className={t.id === selected ? 'sel' : ''} onClick={() => onSelect(t.id)}>
              <td>{t.id}</td>
              <td>{t.title}</td>
              <td>{t.items.length}</td>
              <td>
                {STEPS.map((s) => (
                  <span key={s} title={s} className={`dot ${done.has(s) ? 'on' : ''}`} aria-label={`${s} ${done.has(s) ? 'done' : 'pending'}`} />
                ))}
                <span className="count">{done.size}/5</span>
              </td>
              <td><span className={`badge ${t.status}`}>{t.status}</span></td>
              <td className="mono">{t.workflow_id}</td>
            </tr>
          );
        })}
      </tbody>
    </table>
  );
}
