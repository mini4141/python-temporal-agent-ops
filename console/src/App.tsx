import { useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { api } from './api';
import { TaskList } from './TaskList';

export function App() {
  const qc = useQueryClient();
  const [selected, setSelected] = useState<number>();
  const [title, setTitle] = useState('Collect the status of 20 items');
  const [count, setCount] = useState(20);
  const tasks = useQuery({ queryKey: ['tasks'], queryFn: api.tasks, refetchInterval: 2000 });
  const audit = useQuery({ queryKey: ['audit', selected], queryFn: () => api.audit(selected!), enabled: !!selected, refetchInterval: 2000 });
  const exports = useQuery({ queryKey: ['exports'], queryFn: api.exports, refetchInterval: 3000 });
  const create = useMutation({
    mutationFn: () => api.createTask(title, Array.from({ length: count }, (_, i) => `item-${String(i + 1).padStart(2, '0')}`)),
    onSuccess: (t) => { setSelected(t.id); qc.invalidateQueries({ queryKey: ['tasks'] }); },
  });
  const exp = useMutation({ mutationFn: api.createExport, onSuccess: () => qc.invalidateQueries({ queryKey: ['exports'] }) });
  const task = tasks.data?.find((t) => t.id === selected);

  return (
    <main>
      <header><h1>Agent Ops console</h1><span>Durable AI-agent tasks on Temporal</span></header>
      <section className="row">
        <form onSubmit={(e) => { e.preventDefault(); create.mutate(); }}>
          <input value={title} onChange={(e) => setTitle(e.target.value)} aria-label="Task title" />
          <input type="number" min={1} max={50} value={count} onChange={(e) => setCount(Number(e.target.value))} aria-label="Items" />
          <button type="submit" disabled={create.isPending}>Create task</button>
        </form>
        <button onClick={() => exp.mutate()}>Build CSV export</button>
      </section>
      <section>
        <h2>Tasks</h2>
        {tasks.isLoading ? <p>Loading…</p> : <TaskList tasks={tasks.data ?? []} selected={selected} onSelect={setSelected} />}
      </section>
      {task && (
        <section className="grid">
          <div>
            <h2>Task {task.id}: steps</h2>
            <p className="summary">{task.summary || 'running…'}</p>
            <table><thead><tr><th>Step</th><th>Attempt</th><th>Worker</th><th>At</th></tr></thead>
              <tbody>{task.results.map((r) => (
                <tr key={r.step + r.at}><td>{r.step}</td><td>{r.attempt}</td><td className="mono">{r.worker}</td><td>{r.at.slice(11, 19)}</td></tr>
              ))}</tbody></table>
          </div>
          <div>
            <h2>Audit trail (CDC)</h2>
            <table><thead><tr><th>#</th><th>Op</th><th>Status</th><th>LSN</th></tr></thead>
              <tbody>{(audit.data ?? []).map((a) => (
                <tr key={a.id}><td>{a.id}</td><td>{a.op}</td><td>{String(a.row.status)}</td><td className="mono">{a.lsn}</td></tr>
              ))}</tbody></table>
          </div>
        </section>
      )}
      <section>
        <h2>Exports (Celery)</h2>
        <ul>{(exports.data ?? []).slice(0, 3).map((x) => (
          <li key={x.id}>Export {x.id}: {x.status}, {x.rows} rows {x.status === 'ready' && <a href={api.exportUrl(x.id)}>download CSV</a>}</li>
        ))}</ul>
      </section>
    </main>
  );
}
