import { renderToStaticMarkup } from 'react-dom/server';
import { describe, expect, it } from 'vitest';
import { Workflow } from './Workflow';

describe('Workflow', () => {
  it.each([['ar', 'الحجز خطوة بخطوة'], ['en', 'Booking, step by step']] as const)('%s: both flows, 8 steps, sample note', (l, title) => {
    const html = renderToStaticMarkup(<Workflow locale={l} />);
    expect(html).toContain(title);
    expect((html.match(/<li class="flex flex-col/g) ?? []).length).toBe(8);
    expect(html).not.toMatch(/<img/);
  });
});
