import { render, screen } from '@testing-library/react';
import { TaskList } from './TaskList';
import type { Task } from './api';

const task: Task = {
  id: 7, title: 'collect status', items: ['a', 'b'], status: 'done', workflow_id: 'agent-task-7', summary: '2 items',
  notified_at: null, created_at: '2026-12-12T00:00:00Z',
  results: ['plan', 'fetch', 'summarise', 'store', 'notify'].map((step) => ({ step, output: {}, attempt: 1, worker: 'w', at: '' })),
};

test('shows a finished task with all five steps done', () => {
  render(<TaskList tasks={[task]} onSelect={() => {}} />);
  expect(screen.getByText('collect status')).toBeTruthy();
  expect(screen.getByText('5/5')).toBeTruthy();
  expect(screen.getByLabelText('notify done')).toBeTruthy();
  expect(screen.getByText('agent-task-7')).toBeTruthy();
});
