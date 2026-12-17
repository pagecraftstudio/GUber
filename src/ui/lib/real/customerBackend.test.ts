import { describe, expect, it } from 'vitest';
import { classifyError } from './customerBackend';

describe('bag errors', () => {
  it('maps the bag capacity errors from the database', () => {
    expect(classifyError('P0001', 'no bag space left on this trip')).toBe('bags_unavailable');
    expect(classifyError('P0001', 'too many bags for this trip')).toBe('bags_unavailable');
    expect(classifyError('P0001', 'something else')).toBe('unknown');
  });
});
