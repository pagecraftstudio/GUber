import { describe, expect, it } from 'vitest';
import { PARTNERS_COPY } from './copy';

describe('partners copy', () => {
  it('both languages are complete and the same shape', () => {
    expect(PARTNERS_COPY.ar.features).toHaveLength(PARTNERS_COPY.en.features.length);
    expect(PARTNERS_COPY.ar.finance).toHaveLength(PARTNERS_COPY.en.finance.length);
    expect(PARTNERS_COPY.ar.steps).toHaveLength(PARTNERS_COPY.en.steps.length);
    for (const l of ['ar', 'en'] as const) {
      const c = PARTNERS_COPY[l];
      expect(c.title.length).toBeLessThanOrEqual(120);
      expect(c.description.length).toBeGreaterThan(80);
      expect(c.description.length).toBeLessThanOrEqual(200);
    }
  });
});
