import { describe, expect, it } from 'vitest';
import { bagLimit, bagRoomText, toBagRooms } from './room';

describe('bag room', () => {
  it('maps rows and ignores junk', () => {
    expect(toBagRooms([{ trip_id: 't', max_bags_per_passenger: 2, bags_left: 5 }])).toEqual({ t: { maxPerPassenger: 2, bagsLeft: 5 } });
    expect(toBagRooms(null)).toEqual({});
  });
  it('text: unknown empty, none blocked, otherwise numbers', () => {
    expect(bagRoomText('en', undefined)).toBe('');
    expect(bagRoomText('en', { maxPerPassenger: 0, bagsLeft: 9 })).toMatch(/No bag space/);
    expect(bagRoomText('en', { maxPerPassenger: 2, bagsLeft: 0 })).toMatch(/No bag space/);
    expect(bagRoomText('en', { maxPerPassenger: 2, bagsLeft: 7 })).toBe('Up to 2 per seat, 7 bags left');
    expect(bagRoomText('ar', { maxPerPassenger: 2, bagsLeft: 7 })).toContain('7');
  });
  it('limit: per seat, left, hard max', () => {
    expect(bagLimit(undefined, 2, 20)).toBe(20);
    expect(bagLimit({ maxPerPassenger: 2, bagsLeft: 50 }, 3, 20)).toBe(6);
    expect(bagLimit({ maxPerPassenger: 2, bagsLeft: 4 }, 3, 20)).toBe(4);
    expect(bagLimit({ maxPerPassenger: 0, bagsLeft: 4 }, 1, 20)).toBe(0);
  });
});
