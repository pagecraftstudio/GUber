import { describe, expect, it, vi } from 'vitest';
import { tenantCtx } from '@/test/helpers';
import { makeShuttleDriverService } from './service';
import { shuttleDriverRepository, type ShuttleDriverRepository } from './repository';
import { alightSchema, boardTicketSchema, boardWalkInSchema, closeAboardSchema, identitySchema, voidBoardingSchema } from './schema';
import { toAlightAnswer, toBoardAnswer, toCloseAboardAnswer, toDriverSessions, toIdentityCard, toManifest, toVoidAnswer } from './types';

const S = '00000000-0000-4000-8000-000000008801';
const B = '00000000-0000-4000-8000-000000008802';
const RES = { state: 'loading', replayed: false, reversed: false, late: false } as const;
const ACT = { sessionId: S, expectedState: 'ready', key: 'k1' };

const repo = (): ShuttleDriverRepository => ({
  mySessions: vi.fn(async () => []), manifest: vi.fn(async () => toManifest({})), openLoading: vi.fn(async () => RES), closeLoading: vi.fn(async () => RES),
  depart: vi.fn(async () => RES), arrive: vi.fn(async () => RES), boardTicket: vi.fn(async () => toBoardAnswer({})), boardWalkIn: vi.fn(async () => toBoardAnswer({})),
  addWalkIn: vi.fn(async () => ({ outcome: 'confirmed' as const, bookingId: B, seats: 1, toName: 'x', freeSeats: null, replayed: false })),
  alight: vi.fn(async () => toAlightAnswer({})), closeAboard: vi.fn(async () => toCloseAboardAnswer({})), voidBoarding: vi.fn(async () => toVoidAnswer({})), identity: vi.fn(async () => toIdentityCard({})),
});

describe('permission matrix', () => {
  const driver = tenantCtx(['shuttle.drive']);
  const ops = tenantCtx(['shuttle.operate']);
  const reader = tenantCtx(['shuttle.read']);
  const nobody = tenantCtx(['trips.read']);

  it('driver runs the bus, boards, alights and checks identity', async () => {
    const r = repo(); const s = makeShuttleDriverService(r);
    await s.openLoading(driver, ACT); await s.closeLoading(driver, ACT); await s.depart(driver, ACT); await s.arrive(driver, ACT);
    await s.boardTicket(driver, { sessionId: S, code: 'abc', key: 'k' }); await s.boardWalkIn(driver, { sessionId: S, bookingId: B, key: 'k' });
    await s.addWalkIn(driver, { sessionId: S, toPos: 2, seats: 1, key: 'k' }); await s.alight(driver, { sessionId: S, key: 'k' });
    await s.identity(driver, { sessionId: S, code: 'abc' }); await s.manifest(driver, S); await s.mySessions(driver);
    expect(r.alight).toHaveBeenCalledTimes(1);
  });
  it('driver cannot close aboard or void (manager decisions)', async () => {
    const r = repo(); const s = makeShuttleDriverService(r);
    await expect(s.closeAboard(driver, { sessionId: S, reason: 'end of day', key: 'k' })).rejects.toMatchObject({ code: 'forbidden' });
    await expect(s.voidBoarding(driver, { boardingId: B, reason: 'wrong scan', key: 'k' })).rejects.toMatchObject({ code: 'forbidden' });
    expect(r.closeAboard).not.toHaveBeenCalled(); expect(r.voidBoarding).not.toHaveBeenCalled();
  });
  it('staff with operate can do everything except the driver discovery', async () => {
    const r = repo(); const s = makeShuttleDriverService(r);
    await s.closeAboard(ops, { sessionId: S, reason: 'end of day', key: 'k' }); await s.voidBoarding(ops, { boardingId: B, reason: 'wrong scan', key: 'k' }); await s.depart(ops, ACT);
    await expect(s.mySessions(ops)).rejects.toMatchObject({ code: 'forbidden' });
  });
  it('read-only sees the manifest but changes nothing', async () => {
    const r = repo(); const s = makeShuttleDriverService(r);
    await s.manifest(reader, S);
    await expect(s.depart(reader, ACT)).rejects.toMatchObject({ code: 'forbidden' });
    await expect(s.boardTicket(reader, { sessionId: S, code: 'abc', key: 'k' })).rejects.toMatchObject({ code: 'forbidden' });
    await expect(s.alight(reader, { sessionId: S, key: 'k' })).rejects.toMatchObject({ code: 'forbidden' });
  });
  it('no shuttle permission is refused everywhere and the repository is never reached', async () => {
    const r = repo(); const s = makeShuttleDriverService(r);
    await expect(s.manifest(nobody, S)).rejects.toMatchObject({ code: 'forbidden' });
    await expect(s.openLoading(nobody, ACT)).rejects.toMatchObject({ code: 'forbidden' });
    await expect(s.identity(nobody, { sessionId: S, code: 'abc' })).rejects.toMatchObject({ code: 'forbidden' });
    for (const fn of Object.values(r)) expect(fn).not.toHaveBeenCalled();
  });
  it('authorizes before validating: a forbidden caller learns nothing about the input', async () => {
    const s = makeShuttleDriverService(repo());
    await expect(s.depart(tenantCtx([]), { garbage: true })).rejects.toMatchObject({ code: 'forbidden' });
    await expect(s.depart(driver, { garbage: true })).rejects.toMatchObject({ code: 'validation' });
  });
});

describe('schemas', () => {
  it('refuse a company id and unknown keys', () => {
    expect(boardTicketSchema.safeParse({ sessionId: S, code: 'a', key: 'k', companyId: B }).success).toBe(false);
    expect(boardWalkInSchema.safeParse({ sessionId: S, bookingId: B, key: 'k', company_id: B }).success).toBe(false);
    expect(identitySchema.safeParse({ sessionId: S, code: 'a', extra: 1 }).success).toBe(false);
  });
  it('board ticket needs a code and a key', () => {
    expect(boardTicketSchema.safeParse({ sessionId: S, code: '  ', key: 'k' }).success).toBe(false);
    expect(boardTicketSchema.safeParse({ sessionId: S, code: 'a', key: '' }).success).toBe(false);
    expect(boardTicketSchema.safeParse({ sessionId: S, code: 'a'.repeat(201), key: 'k' }).success).toBe(false);
    expect(boardTicketSchema.safeParse({ sessionId: S, code: 'a', key: 'k' }).success).toBe(true);
  });
  it('alight: omitted list = everyone due; list is 1..100 with no repeats', () => {
    expect(alightSchema.safeParse({ sessionId: S, key: 'k' }).success).toBe(true);
    expect(alightSchema.safeParse({ sessionId: S, boardingIds: [], key: 'k' }).success).toBe(false);
    expect(alightSchema.safeParse({ sessionId: S, boardingIds: [B, B.toUpperCase()], key: 'k' }).success).toBe(false);
    expect(alightSchema.safeParse({ sessionId: S, boardingIds: [B], key: 'k' }).success).toBe(true);
    const many = Array.from({ length: 101 }, (_, i) => `00000000-0000-4000-8000-${String(i).padStart(12, '0')}`);
    expect(alightSchema.safeParse({ sessionId: S, boardingIds: many, key: 'k' }).success).toBe(false);
  });
  it('close aboard and void need a reason of 3..300 chars', () => {
    expect(closeAboardSchema.safeParse({ sessionId: S, reason: 'no', key: 'k' }).success).toBe(false);
    expect(closeAboardSchema.safeParse({ sessionId: S, reason: 'x'.repeat(301), key: 'k' }).success).toBe(false);
    expect(voidBoardingSchema.safeParse({ boardingId: B, reason: 'wrong scan', key: 'k' }).success).toBe(true);
    expect(voidBoardingSchema.safeParse({ boardingId: 'nope', reason: 'wrong scan', key: 'k' }).success).toBe(false);
  });
});

describe('mappers', () => {
  it('board answer: known outcome kept, unknown becomes unknown, junk is safe', () => {
    expect(toBoardAnswer({ outcome: 'wrong_station', expected_pos: 2, expected_name: 'B', here_pos: 1 })).toMatchObject({ outcome: 'wrong_station', expectedPos: 2, expectedName: 'B', herePos: 1 });
    expect(toBoardAnswer({ outcome: 'from_the_future' }).outcome).toBe('unknown');
    expect(toBoardAnswer(null).outcome).toBe('unknown');
    expect(toBoardAnswer({ outcome: 'boarded', complete: true, replayed: true, passenger: 'Sara' })).toMatchObject({ complete: true, replayed: true, passenger: 'Sara' });
  });
  it('manifest maps names and counts; never a phone field', () => {
    const m = toManifest({ session: { id: S, state: 'loading', pos: 1, capacity: 14, is_last_station: false, station_name: 'Gate' },
      aboard: [{ boarding_id: B, booking_id: B, ticket_index: 1, name: 'Walk-in', from_pos: 1, to_pos: 3, from_name: 'A', to_name: 'C', due_here: true }], aboard_count: 1,
      boarding_here: [{ booking_id: B, name: 'Sara', seats: 2, boarded_seats: 1, to_pos: 3, to_name: 'C' }], alighting_by_station: [{ pos: 3, name: 'C', seats: 1 }], free_ahead: [{ from_pos: 1, to_pos: 2, to_name: 'B', free: 13 }] });
    expect(m.aboard[0]).toMatchObject({ name: 'Walk-in', dueHere: true });
    expect(m.session).toMatchObject({ capacity: 14, stationName: 'Gate' });
    expect(JSON.stringify(m)).not.toMatch(/phone/i);
    expect(m.freeAhead[0]).toMatchObject({ toPos: 2, toName: 'B', free: 13 });
    expect(toManifest(undefined)).toMatchObject({ aboard: [], aboardCount: 0 });
  });
  it('driver sessions drop rows without an id', () => {
    expect(toDriverSessions([{ session_id: S, state: 'ready', bus_label: 'B1', capacity: 14 }, { state: 'ready' }])).toHaveLength(1);
    expect(toDriverSessions(null)).toEqual([]);
  });
  it('void, alight and close answers have safe defaults', () => {
    expect(toVoidAnswer({ booking_ended_as: 'no_show', voided_unscanned_tickets: 2 })).toMatchObject({ bookingEndedAs: 'no_show', voidedUnscannedTickets: 2 });
    expect(toVoidAnswer({ booking_ended_as: 'weird' }).bookingEndedAs).toBeNull();
    expect(toAlightAnswer({ outcome: 'alighted', alighted: 2, still_due: 1 })).toMatchObject({ outcome: 'alighted', alighted: 2, stillDue: 1 });
    expect(toAlightAnswer({}).outcome).toBe('nothing_to_alight');
    expect(toCloseAboardAnswer({ outcome: 'closed', alighted: 3 })).toMatchObject({ outcome: 'closed', alighted: 3 });
  });
  it('identity card: student and booking optional, phone never read', () => {
    const c = toIdentityCard({ verdict: 'ok', kind: 'masar_id', verified: true, student: { name: null, masar_id: 'M-1', phone: '010' }, booking: { booking_id: B, status: 'confirmed', seats: 2, boarded_seats: 0, valid_seats: 2, from_name: 'A', to_name: 'C' } });
    expect(c).toMatchObject({ kind: 'masar_id', verified: true, student: { name: null, masarId: 'M-1' }, booking: { validSeats: 2 } });
    expect(JSON.stringify(c)).not.toContain('010');
    expect(toIdentityCard({ verdict: 'not_found', student: null, booking: null })).toMatchObject({ student: null, booking: null });
  });
});

describe('repository', () => {
  it('maps a database refusal through mapDbError and sends the exact RPC arguments', async () => {
    const rpc = vi.fn(async () => ({ data: null, error: { code: '23514', message: 'not_due_here' } }));
    const ctx = tenantCtx(['shuttle.drive'], { db: { rpc } as never });
    await expect(shuttleDriverRepository.alight(ctx, { sessionId: S, boardingIds: [B], key: 'k' })).rejects.toMatchObject({ code: 'business_rule', detail: 'shuttle_not_due_here' });
    expect(rpc).toHaveBeenCalledWith('shuttle_alight', { p_session: S, p_boarding_ids: [B], p_key: 'k' });
  });
  it('never sends a company id', async () => {
    const rpc = vi.fn(async () => ({ data: {}, error: null }));
    const ctx = tenantCtx(['shuttle.drive'], { db: { rpc } as never });
    await shuttleDriverRepository.boardTicket(ctx, { sessionId: S, code: 'abc', key: 'k' });
    await shuttleDriverRepository.alight(ctx, { sessionId: S, key: 'k' });
    for (const [, args] of rpc.mock.calls as unknown as [string, Record<string, unknown>][]) expect(Object.keys(args).join()).not.toMatch(/company/);
    expect(rpc).toHaveBeenLastCalledWith('shuttle_alight', { p_session: S, p_boarding_ids: null, p_key: 'k' });
  });
});
