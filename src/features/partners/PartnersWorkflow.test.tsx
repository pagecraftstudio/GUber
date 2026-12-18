import { renderToStaticMarkup } from 'react-dom/server';
import { describe, expect, it } from 'vitest';
import { PartnersWorkflow } from './PartnersWorkflow';

describe('PartnersWorkflow', () => {
  it.each([['ar', 'اللي هتشوفه جوه مسار'], ['en', 'What you will see inside MASAR']] as const)('%s: dashboard and driver flows, 5 steps, no images', (l, title) => {
    const html = renderToStaticMarkup(<PartnersWorkflow locale={l} />);
    expect(html).toContain(title);
    expect((html.match(/<li class="flex flex-col/g) ?? []).length).toBe(5);
    expect(html).not.toMatch(/<img/);
  });
});
