import { describe, expect, it } from 'vitest';
import { an } from './arNum';

describe('an', () => {
  it('formats numbers with Arabic-Indic digits and passes preformatted values through', () => {
    expect(an(3)).toBe('٣');
    expect(an(12)).toBe('١٢');
    expect(an('٤٠ ج.م')).toBe('٤٠ ج.م');
    expect(an(undefined)).toBe('');
  });
});
