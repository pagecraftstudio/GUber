import { describe, expect, it, vi } from 'vitest';
import { tenantCtx } from '@/test/helpers';
import type { ShuttleAssignRepository } from './repository';
import { haltSchema, moveBookingSchema, replaceDriverSchema, replaceVehicleSchema } from './schema';
import { makeShuttleAssignService } from './service';
import { toDriverSwap, toHalt, toMove, toSwap } from './types';

const S = '00000000-0000-4000-8000-000000009701';
const X = '00000000-0000-4000-8000-000000009702';
const B = '00000000-0000-4000-8000-000000009703';
const R = '00000000-0000-4000-8000-000000009704';
const WHY = 'engine failure';

const repo = (): ShuttleAssignRepository => ({
  replaceDriver: vi.fn(async () => toDriverSwap({})), replaceVehicle: vi.fn(async () => toSwap({})), halt: vi.fn(async () => toHalt({})), resume: vi.fn(async () => toSwap({})),
  moveBooking: vi.fn(async () => toMove({})), haltedSessionIds: vi.fn(async () => []), history: vi.fn(async () => []),
});

describe('permission matrix', () => {
  const ops = tenantCtx(['shuttle.read', 'shuttle.assign']);
  const manager = tenantCtx(['shuttle.read', 'shuttle.assign', 'shuttle.config', 'shuttle.confirm']);
  const booking = tenantCtx(['shuttle.read', 'shuttle.confirm']);
  const reader = tenantCtx(['shuttle.read']);

  it('replacing a driver or a bus needs shuttle.assign', async () => {
    const r = repo(); const s = makeShuttleAssignService(r);
    await s.replaceDriver(ops, { sessionId: S, newDriverId: X, reason: WHY, key: 'k' });
    await s.replaceVehicle(ops, { sessionId: S, newBusId: X, reason: WHY, key: 'k' });
    expect(r.replaceDriver).toHaveBeenCalledTimes(1); expect(r.replaceVehicle).toHaveBeenCalledTimes(1);
    for (const c of [reader, booking]) {
      await expect(s.replaceDriver(c, { sessionId: S, newDriverId: X, reason: WHY, key: 'k' })).rejects.toMatchObject({ code: 'forbidden' });
      await expect(s.replaceVehicle(c, { sessionId: S, newBusId: X, reason: WHY, key: 'k' })).rejects.toMatchObject({ code: 'forbidden' });
    }
    expect(r.replaceDriver).toHaveBeenCalledTimes(1); expect(r.replaceVehicle).toHaveBeenCalledTimes(1);
  });
  it('halting and resuming are manager decisions (shuttle.config), operations cannot', async () => {
    const r = repo(); const s = makeShuttleAssignService(r);
    await expect(s.halt(ops, { sessionId: S, reason: WHY, key: 'k' })).rejects.toMatchObject({ code: 'forbidden' });
    await expect(s.resume(ops, { sessionId: S, newBusId: X, reason: WHY, key: 'k' })).rejects.toMatchObject({ code: 'forbidden' });
    expect(r.halt).not.toHaveBeenCalled(); expect(r.resume).not.toHaveBeenCalled();
    await s.halt(manager, { sessionId: S, reason: WHY, key: 'k' }); await s.resume(manager, { sessionId: S, newBusId: X, reason: WHY, key: 'k' });
    expect(r.halt).toHaveBeenCalledTimes(1); expect(r.resume).toHaveBeenCalledTimes(1);
  });
  it('moving a booking needs shuttle.confirm', async () => {
    const r = repo(); const s = makeShuttleAssignService(r);
    await expect(s.moveBooking(ops, { bookingId: B, toRunId: R, reason: WHY, key: 'k' })).rejects.toMatchObject({ code: 'forbidden' });
    await s.moveBooking(booking, { bookingId: B, toRunId: R, reason: WHY, key: 'k' });
    expect(r.moveBooking).toHaveBeenCalledTimes(1);
  });
  it('reads need shuttle.read', async () => {
    const r = repo(); const s = makeShuttleAssignService(r);
    const nobody = tenantCtx([]);
    await expect(s.history(nobody, [S])).rejects.toMatchObject({ code: 'forbidden' });
    await expect(s.haltedSessionIds(nobody, [S])).rejects.toMatchObject({ code: 'forbidden' });
    await s.history(reader, [S]); await s.haltedSessionIds(reader, [S]);
    expect(r.history).toHaveBeenCalledTimes(1); expect(r.haltedSessionIds).toHaveBeenCalledTimes(1);
  });
});

describe('validation: authorize first, validate next, the repository only gets clean input', () => {
  const manager = tenantCtx(['shuttle.read', 'shuttle.assign', 'shuttle.config', 'shuttle.confirm']);
  it('rejects short reasons, bad ids, empty keys and extra keys (no company id is ever accepted)', async () => {
    const r = repo(); const s = makeShuttleAssignService(r);
    await expect(s.halt(manager, { sessionId: S, reason: 'x', key: 'k' })).rejects.toMatchObject({ code: 'validation' });
    await expect(s.halt(manager, { sessionId: 'nope', reason: WHY, key: 'k' })).rejects.toMatchObject({ code: 'validation' });
    await expect(s.halt(manager, { sessionId: S, reason: WHY, key: '' })).rejects.toMatchObject({ code: 'validation' });
    await expect(s.replaceVehicle(manager, { sessionId: S, newBusId: X, reason: WHY, key: 'k', companyId: S })).rejects.toMatchObject({ code: 'validation' });
    expect(r.halt).not.toHaveBeenCalled(); expect(r.replaceVehicle).not.toHaveBeenCalled();
  });
  it('the schemas accept the happy path', () => {
    expect(replaceDriverSchema.safeParse({ sessionId: S, newDriverId: X, reason: WHY, key: 'k' }).success).toBe(true);
    expect(replaceVehicleSchema.safeParse({ sessionId: S, newBusId: X, reason: WHY, key: 'k' }).success).toBe(true);
    expect(haltSchema.safeParse({ sessionId: S, reason: WHY, key: 'k' }).success).toBe(true);
    expect(moveBookingSchema.safeParse({ bookingId: B, toRunId: R, reason: WHY, key: 'k' }).success).toBe(true);
  });
});

describe('answer mappers', () => {
  it('maps a no_capacity swap with the overloaded segments and bookings', () => {
    const a = toSwap({ outcome: 'no_capacity', old_session_id: S, new_capacity: 2, overloaded_segments: [0, 1], overloaded_bookings: [{ booking_id: B, seats: 2, from_pos: 0, to_pos: 2, status: 'boarded' }], replayed: false });
    expect(a).toMatchObject({ outcome: 'no_capacity', newCapacity: 2, overloadedSegments: [0, 1], replayed: false });
    expect(a.overloadedBookings).toEqual([{ bookingId: B, seats: 2, fromPos: 0, toPos: 2, status: 'boarded' }]);
  });
  it('maps a replaced swap (station) and a resume (road) the same way', () => {
    expect(toSwap({ outcome: 'replaced', old_session_id: S, new_session_id: X, capacity: 4, affected_bookings: 3 })).toMatchObject({ outcome: 'replaced', newSessionId: X, newCapacity: 4, affectedBookings: 3 });
  });
  it('maps halt answers and an unknown outcome becomes unknown, never a crash', () => {
    expect(toHalt({ outcome: 'halted', aboard: 4 })).toMatchObject({ outcome: 'halted', aboard: 4 });
    expect(toHalt({ outcome: 'not_in_transit', state: 'arrived' })).toMatchObject({ outcome: 'not_in_transit', state: 'arrived' });
    expect(toHalt({ outcome: 'from_the_future' }).outcome).toBe('unknown');
    expect(toSwap(null).outcome).toBe('unknown'); expect(toMove(undefined).outcome).toBe('unknown');
  });
  it('maps move answers', () => {
    for (const o of ['moved', 'already_there', 'not_confirmed', 'run_closed', 'too_late']) expect(toMove({ outcome: o }).outcome).toBe(o);
    expect(toMove({ outcome: 'no_capacity', overloaded_segments: [1] }).overloadedSegments).toEqual([1]);
  });
  it('maps the driver swap', () => {
    expect(toDriverSwap({ session_id: S, old_driver_id: B, new_driver_id: X, replayed: true })).toEqual({ sessionId: S, oldDriverId: B, newDriverId: X, replayed: true });
  });
});
