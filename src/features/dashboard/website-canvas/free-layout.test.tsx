// @vitest-environment jsdom
import { describe, expect, it, vi } from 'vitest';
import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { DsLangProvider } from '@/ds/lang';

const saved: string[] = [];
vi.mock('../website-actions', () => ({
  setSectionLayoutFormAction: async (_p: unknown, fd: FormData) => { saved.push(String(fd.get('layout'))); return { status: 'success', message: 'saved' }; },
}));
import { FreeLayoutCard } from './FreeLayoutCard';

const section = { id: 's1', pageId: 'p1', type: 'free', content: { layout: { rows: 8, elements: [] } }, updatedAt: 'x' } as never;
const show = () => render(<DsLangProvider value="en"><FreeLayoutCard section={section} /></DsLangProvider>);

describe('free layout card', () => {
  it('adds a text box, nudges it with the keyboard, undoes', async () => {
    show();
    fireEvent.click(screen.getByRole('button', { name: /add text box/i }));
    await waitFor(() => expect(saved.length).toBe(1));
    const box = screen.getByRole('button', { name: /^Text, column 1, row 1, 6×2/ });
    fireEvent.keyDown(box, { key: 'ArrowRight' });
    await waitFor(() => expect(saved.length).toBe(2));
    expect(JSON.parse(saved[1]!).elements[0].x).toBe(1);
    fireEvent.click(screen.getByRole('button', { name: /undo/i }));
    await waitFor(() => expect(saved.length).toBe(3));
    expect(JSON.parse(saved[2]!).elements[0].x).toBe(0);
  });
});
