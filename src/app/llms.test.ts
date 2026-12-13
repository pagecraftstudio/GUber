import { describe, expect, it, vi } from 'vitest';

vi.mock('server-only', () => ({}));
import { llmsText } from './llms.txt/route';

describe('llms.txt', () => {
  it('names the brand with Egypt, links absolute public pages only', () => {
    const t = llmsText('https://www.masarbus.com');
    expect(t).toContain('MasarBus Egypt');
    expect(t).toContain('https://www.masarbus.com/partners');
    expect(t).not.toMatch(/\/dashboard|\/admin|\/api\//);
  });
});
