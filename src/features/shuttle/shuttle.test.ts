import { describe, expect, it, vi } from 'vitest';
import { AppError } from '@/lib/errors';
import { mapDbError } from '@/lib/db/map-error';
import { fakeDb, opsOf, tenantCtx } from '@/test/helpers';
import { makeShuttleService } from './service';
import { shuttleRepository, type ShuttleRepository } from './repository';
import { arriveSchema, cancelBookingSchema, cancelDaySchema, decideSchema, walkInSchema, faresSaveSchema, outOfServiceSchema, serviceSaveSchema, sessionActionSchema, startDaySchema } from './schema';
import { toActionResult, toDecisionResult, toRequestsBoard, toWalkInResult, toFare, toOverview, toService, toStartResult, toVehicleDetail } from './types';

const ID = '00000000-0000-4000-8000-000000000201';
const S1 = '00000000-0000-4000-8000-000000006901';
const S2 = '00000000-0000-4000-8000-000000006902';
const svc = { routeId: ID, name: 'Campus shuttle', outboundDirection: 'forward', allowReverse: true, requestTtlMinutes: 20, allowWalkIn: true, maxSeatsPerRequest: 4, hubStopId: null };

const RES = { state: 'loading', replayed: false, reversed: false, late: false } as const;
const repo = (): ShuttleRepository => ({
  isEnabled: vi.fn(async () => true), liveServiceForRoute: vi.fn(async () => null), listFares: vi.fn(async () => []),
  saveService: vi.fn(async () => ID), setServiceActive: vi.fn(async () => undefined), saveFares: vi.fn(async () => 0),
  listLiveServices: vi.fn(async () => []), overview: vi.fn(async () => ({ serviceDate: '2026-12-01', day: null, sessions: [] })),
  openDays: vi.fn(async () => [{ id: 'd1', serviceDate: '2026-11-30' }]),
  startDay: vi.fn(async () => ({ dayId: ID, replayed: false, sessionCount: 1 })), cancelDay: vi.fn(async () => undefined),
  vehicleDetail: vi.fn(async () => toVehicleDetail({ session: { id: ID }, run: {} })), openLoading: vi.fn(async () => RES), closeLoading: vi.fn(async () => RES), depart: vi.fn(async () => RES),
  arrive: vi.fn(async () => RES), setOutOfService: vi.fn(async () => RES), returnToService: vi.fn(async () => RES), endSession: vi.fn(async () => RES),
  requestsBoard: vi.fn(async () => toRequestsBoard({})), runBookings: vi.fn(async () => []), decide: vi.fn(async () => toDecisionResult({ outcome: 'confirmed', booking_id: ID, status: 'confirmed' })),
  cancelBooking: vi.fn(async () => toDecisionResult({ outcome: 'cancelled', booking_id: ID, status: 'cancelled' })), addWalkIn: vi.fn(async () => toWalkInResult({ outcome: 'confirmed', seats: 1 })),
});

describe('serviceSaveSchema (mirrors shuttle_services checks, migration 0074)', () => {
  it('accepts a normal service and a hub stop', () => {
    expect(serviceSaveSchema.safeParse(svc).success).toBe(true);
    expect(serviceSaveSchema.safeParse({ ...svc, hubStopId: S1 }).success).toBe(true);
  });
  it('bounds ttl, seats, direction and name', () => {
    expect(serviceSaveSchema.safeParse({ ...svc, requestTtlMinutes: 0 }).success).toBe(false);
    expect(serviceSaveSchema.safeParse({ ...svc, requestTtlMinutes: 241 }).success).toBe(false);
    expect(serviceSaveSchema.safeParse({ ...svc, maxSeatsPerRequest: 0 }).success).toBe(false);
    expect(serviceSaveSchema.safeParse({ ...svc, maxSeatsPerRequest: 21 }).success).toBe(false);
    expect(serviceSaveSchema.safeParse({ ...svc, outboundDirection: 'sideways' }).success).toBe(false);
    expect(serviceSaveSchema.safeParse({ ...svc, name: '   ' }).success).toBe(false);
  });
  it('refuses a company id and unknown keys', () => {
    expect(serviceSaveSchema.safeParse({ ...svc, companyId: ID }).success).toBe(false);
    expect(serviceSaveSchema.safeParse({ ...svc, isActive: false }).success).toBe(false);
  });
});

describe('faresSaveSchema', () => {
  const f = (from: string, to: string, price: number) => ({ fromStopId: from, toStopId: to, price });
  it('accepts a matrix with both directions priced separately', () => {
    expect(faresSaveSchema.safeParse({ serviceId: ID, fares: [f(S1, S2, 10), f(S2, S1, 12)] }).success).toBe(true);
    expect(faresSaveSchema.safeParse({ serviceId: ID, fares: [] }).success).toBe(true);
  });
  it('refuses same stop, duplicate pair, negative and 3-decimal prices, and more than 2000 rows', () => {
    expect(faresSaveSchema.safeParse({ serviceId: ID, fares: [f(S1, S1, 5)] }).success).toBe(false);
    expect(faresSaveSchema.safeParse({ serviceId: ID, fares: [f(S1, S2, 5), f(S1, S2, 6)] }).success).toBe(false);
    expect(faresSaveSchema.safeParse({ serviceId: ID, fares: [f(S1, S2, -1)] }).success).toBe(false);
    expect(faresSaveSchema.safeParse({ serviceId: ID, fares: [f(S1, S2, 1.555)] }).success).toBe(false);
    expect(faresSaveSchema.safeParse({ serviceId: ID, fares: Array.from({ length: 2001 }, () => f(S1, S2, 1)) }).success).toBe(false);
  });
});

describe('shuttle service: authorize -> validate -> repository', () => {
  it('reads need shuttle.read, writes need shuttle.config (a reader cannot write)', async () => {
    const r = repo();
    const s = makeShuttleService(r);
    const reader = tenantCtx(['shuttle.read']);
    await expect(s.isEnabled(reader)).resolves.toBe(true);
    await expect(s.saveService(reader, svc)).rejects.toMatchObject({ code: 'forbidden' });
    await expect(s.setServiceActive(reader, { serviceId: ID, active: false })).rejects.toMatchObject({ code: 'forbidden' });
    await expect(s.saveFares(reader, { serviceId: ID, fares: [] })).rejects.toMatchObject({ code: 'forbidden' });
    expect(r.saveService).not.toHaveBeenCalled();
    await expect(s.isEnabled(tenantCtx(['routes.read']))).rejects.toBeInstanceOf(AppError);
    await expect(s.liveServiceForRoute(tenantCtx(['shuttle.drive']), ID)).rejects.toMatchObject({ code: 'forbidden' });
  });
  it('a configurer writes; bad input never reaches the repository', async () => {
    const r = repo();
    const s = makeShuttleService(r);
    const cfg = tenantCtx(['shuttle.read', 'shuttle.config']);
    await expect(s.saveService(cfg, svc)).resolves.toBe(ID);
    await expect(s.saveService(cfg, { ...svc, requestTtlMinutes: 0 })).rejects.toMatchObject({ code: 'validation' });
    await expect(s.saveFares(cfg, { serviceId: 'nope', fares: [] })).rejects.toMatchObject({ code: 'validation' });
    expect(r.saveService).toHaveBeenCalledTimes(1);
    expect(r.saveFares).not.toHaveBeenCalled();
  });
});

describe('shuttle repository: what it asks the database', () => {
  it('scopes reads by the session company, never by input', async () => {
    const { db, calls } = fakeDb({ data: null });
    const ctx = tenantCtx(['shuttle.read'], { db });
    await shuttleRepository.liveServiceForRoute(ctx, ID);
    const eqs = opsOf(calls[0]!, 'eq');
    expect(eqs).toContainEqual(['company_id', ctx.companyId]);
    expect(eqs).toContainEqual(['route_id', ID]);
    expect(eqs).toContainEqual(['is_active', true]);
  });
  it('sends snake_case rpc args and the session company only to is_enabled', async () => {
    const { db, calls } = fakeDb({ data: true });
    const ctx = tenantCtx(['shuttle.read', 'shuttle.config'], { db });
    await expect(shuttleRepository.isEnabled(ctx)).resolves.toBe(true);
    expect(calls[0]!.target).toBe('rpc:shuttle_is_enabled');
    expect(opsOf(calls[0]!, 'args')[0]![0]).toEqual({ p_company: ctx.companyId });
    const f = fakeDb({ data: 1 });
    await shuttleRepository.saveFares(tenantCtx(['shuttle.config'], { db: f.db }), { serviceId: ID, fares: [{ fromStopId: S1, toStopId: S2, price: 10 }] });
    expect(opsOf(f.calls[0]!, 'args')[0]![0]).toEqual({ p_service_id: ID, p_fares: [{ from_stop_id: S1, to_stop_id: S2, price: 10 }] });
  });
  it('maps rows (numeric price may arrive as a string)', () => {
    expect(toFare({ id: ID, service_id: ID, from_stop_id: S1, to_stop_id: S2, price: '12.50' }).price).toBe(12.5);
    expect(toService({ id: ID, route_id: ID, name: 'x', outbound_direction: 'backward', allow_reverse: false, request_ttl_minutes: 5, allow_walk_in: false, max_seats_per_request: 2, hub_stop_id: S1, is_active: true, created_at: '', updated_at: '' }).outboundDirection).toBe('backward');
  });
});

describe('mapDbError: shuttle messages (migration 0074)', () => {
  it('plan gate is forbidden with a stable detail', () => {
    const e = mapDbError({ code: '42501', message: 'shuttle operations are not included in the plan' });
    expect([e.code, e.detail]).toEqual(['forbidden', 'shuttle_not_in_plan']);
  });
  it('second live service, duplicate pair and stops off the route', () => {
    expect(mapDbError({ code: '23505', message: 'the route already has a live shuttle service' })).toMatchObject({ code: 'conflict', detail: 'shuttle_service_exists' });
    expect(mapDbError({ code: '22023', message: 'duplicate station pair in fares' })).toMatchObject({ code: 'validation', detail: 'duplicate_fare_pair' });
    expect(mapDbError({ code: '23514', message: 'fare stops must belong to the service route' })).toMatchObject({ code: 'business_rule', detail: 'shuttle_stop_not_on_route' });
    expect(mapDbError({ code: '23514', message: 'hub stop does not belong to the route' })).toMatchObject({ code: 'business_rule', detail: 'shuttle_stop_not_on_route' });
  });
});

const B1 = '00000000-0000-4000-8000-000000007021';
const B2 = '00000000-0000-4000-8000-000000007022';
const D1 = '00000000-0000-4000-8000-000000007031';
const D2 = '00000000-0000-4000-8000-000000007032';
const veh = (busId: string, driverId: string, startStationIdx = 0, direction: 'forward' | 'backward' = 'forward') => ({ busId, driverId, startStationIdx, direction });
const day = { serviceId: ID, serviceDate: '2026-12-01', key: 'k-1', vehicles: [veh(B1, D1), veh(B2, D2, 2, 'backward')] };

describe('startDaySchema (mirrors shuttle_start_day input checks, migration 0075)', () => {
  it('accepts one or many vehicles in either direction', () => {
    expect(startDaySchema.safeParse(day).success).toBe(true);
    expect(startDaySchema.safeParse({ ...day, vehicles: [veh(B1, D1)] }).success).toBe(true);
  });
  it('refuses an empty list, more than 50, a repeated bus or driver, a bad direction, a bad date, a blank key', () => {
    expect(startDaySchema.safeParse({ ...day, vehicles: [] }).success).toBe(false);
    expect(startDaySchema.safeParse({ ...day, vehicles: Array.from({ length: 51 }, (_, i) => veh(`00000000-0000-4000-8000-${String(i).padStart(12, '1')}`, `00000000-0000-4000-8000-${String(i).padStart(12, '2')}`)) }).success).toBe(false);
    expect(startDaySchema.safeParse({ ...day, vehicles: [veh(B1, D1), veh(B1, D2)] }).success).toBe(false);
    expect(startDaySchema.safeParse({ ...day, vehicles: [veh(B1, D1), veh(B2, D1)] }).success).toBe(false);
    expect(startDaySchema.safeParse({ ...day, vehicles: [{ ...veh(B1, D1), direction: 'sideways' }] }).success).toBe(false);
    expect(startDaySchema.safeParse({ ...day, vehicles: [veh(B1, D1, -1)] }).success).toBe(false);
    expect(startDaySchema.safeParse({ ...day, serviceDate: '01/12/2026' }).success).toBe(false);
    expect(startDaySchema.safeParse({ ...day, key: '  ' }).success).toBe(false);
  });
  it('refuses a company id and extra keys', () => {
    expect(startDaySchema.safeParse({ ...day, companyId: ID }).success).toBe(false);
    expect(startDaySchema.safeParse({ ...day, vehicles: [{ ...veh(B1, D1), extra: 1 }] }).success).toBe(false);
  });
  it('cancel needs a 3 to 300 character reason', () => {
    expect(cancelDaySchema.safeParse({ dayId: ID, reason: 'mistake' }).success).toBe(true);
    expect(cancelDaySchema.safeParse({ dayId: ID, reason: 'x' }).success).toBe(false);
    expect(cancelDaySchema.safeParse({ dayId: ID, reason: 'x'.repeat(301) }).success).toBe(false);
  });
});

describe('shuttle service: open days (forgotten day stays reachable)', () => {
  it('needs shuttle.read, validates the service id, and returns the repository list', async () => {
    const r = repo();
    const s = makeShuttleService(r);
    await expect(s.openDays(tenantCtx(['shuttle.read']), { serviceId: ID })).resolves.toEqual([{ id: 'd1', serviceDate: '2026-11-30' }]);
    await expect(s.openDays(tenantCtx(['shuttle.drive']), { serviceId: ID })).rejects.toMatchObject({ code: 'forbidden' });
    await expect(s.openDays(tenantCtx(['shuttle.read']), { serviceId: 'nope' })).rejects.toMatchObject({ code: 'validation' });
  });
});

describe('shuttle service: day operations', () => {
  it('start and cancel need shuttle.operate; overview and listing need shuttle.read', async () => {
    const r = repo();
    const s = makeShuttleService(r);
    const reader = tenantCtx(['shuttle.read']);
    await expect(s.overview(reader, { serviceId: ID })).resolves.toBeTruthy();
    await expect(s.listLiveServices(reader)).resolves.toEqual([]);
    await expect(s.startDay(reader, day)).rejects.toMatchObject({ code: 'forbidden' });
    await expect(s.cancelDay(reader, { dayId: ID, reason: 'mistake' })).rejects.toMatchObject({ code: 'forbidden' });
    await expect(s.overview(tenantCtx(['shuttle.drive']), { serviceId: ID })).rejects.toMatchObject({ code: 'forbidden' });
    expect(r.startDay).not.toHaveBeenCalled();
    const op = tenantCtx(['shuttle.read', 'shuttle.operate']);
    await expect(s.startDay(op, day)).resolves.toMatchObject({ dayId: ID });
    await expect(s.cancelDay(op, { dayId: ID, reason: 'mistake' })).resolves.toBeUndefined();
  });
  it('the configurer role alone cannot run the day, and bad input never reaches the repository', async () => {
    const r = repo();
    const s = makeShuttleService(r);
    await expect(s.startDay(tenantCtx(['shuttle.config']), day)).rejects.toMatchObject({ code: 'forbidden' });
    await expect(s.startDay(tenantCtx(['shuttle.operate']), { ...day, vehicles: [] })).rejects.toMatchObject({ code: 'validation' });
    await expect(s.overview(tenantCtx(['shuttle.read']), { serviceId: 'nope' })).rejects.toMatchObject({ code: 'validation' });
    expect(r.startDay).not.toHaveBeenCalled();
    expect(r.overview).not.toHaveBeenCalled();
  });
});

describe('shuttle repository: day rpc arguments and mapping', () => {
  it('sends snake_case rpc args and no company id', async () => {
    const { db, calls } = fakeDb({ data: { day_id: ID, replayed: true, sessions: [{}, {}] } });
    const ctx = tenantCtx(['shuttle.operate'], { db });
    const out = await shuttleRepository.startDay(ctx, startDaySchema.parse(day));
    expect(out).toEqual({ dayId: ID, replayed: true, sessionCount: 2 });
    expect(calls[0]!.target).toBe('rpc:shuttle_start_day');
    const args = opsOf(calls[0]!, 'args')[0]![0] as Record<string, unknown>;
    expect(Object.keys(args).sort()).toEqual(['p_key', 'p_service_date', 'p_service_id', 'p_vehicles']);
    expect((args.p_vehicles as unknown[])[1]).toEqual({ bus_id: B2, driver_id: D2, start_station_idx: 2, direction: 'backward' });
    const c = fakeDb({ data: null });
    await shuttleRepository.cancelDay(tenantCtx(['shuttle.operate'], { db: c.db }), { dayId: ID, reason: 'mistake' });
    expect(opsOf(c.calls[0]!, 'args')[0]![0]).toEqual({ p_day_id: ID, p_reason: 'mistake' });
  });
  it('maps the overview jsonb, including a day that was not started', () => {
    expect(toOverview({ service_date: '2026-12-01', day: null, sessions: [] })).toEqual({ serviceDate: '2026-12-01', day: null, sessions: [] });
    const o = toOverview({ service_date: '2026-12-01', day: { id: ID, status: 'open', opened_at: 'x', stations: [{ idx: 0, stop_id: S1, name: 'Campus', offset_minutes: 0 }] },
      sessions: [{ id: ID, state: 'ready', run_id: ID, run_no: 1, direction: 'forward', capacity: 10, bus_id: B1, plate: 'P-1', driver_id: D1, driver_name: 'Ali', station_pos: 0, station_name: 'Campus' }] });
    expect(o.day?.stations[0]).toEqual({ idx: 0, stopId: S1, name: 'Campus' });
    expect(o.sessions[0]).toMatchObject({ plate: 'P-1', driverName: 'Ali', stationName: 'Campus', runNo: 1 });
    expect(toStartResult({ day_id: ID, sessions: [] })).toEqual({ dayId: ID, replayed: false, sessionCount: 0 });
  });
});

describe('mapDbError: shuttle day messages (migration 0075)', () => {
  it.each([
    ['23505', 'a shuttle day already exists for this date', 'conflict', 'shuttle_day_exists'],
    ['23505', 'bus is already in a live shuttle session', 'conflict', 'shuttle_bus_busy'],
    ['23505', 'driver is already in a live shuttle session', 'conflict', 'shuttle_driver_busy'],
    ['23514', 'bus has a scheduled trip in that window', 'business_rule', 'shuttle_bus_trip_conflict'],
    ['23514', 'driver has a scheduled trip in that window', 'business_rule', 'shuttle_driver_trip_conflict'],
    ['23514', 'route needs at least two active stops', 'business_rule', 'shuttle_route_stops'],
    ['23514', 'day has started and cannot be cancelled', 'business_rule', 'shuttle_day_started'],
    ['22023', 'invalid service date', 'validation', 'shuttle_invalid_date'],
    ['22023', 'invalid start station', 'validation', 'shuttle_invalid_start'],
    ['22023', 'invalid vehicle list', 'validation', 'shuttle_invalid_vehicles'],
  ])('%s %s', (code, message, appCode, detail) => {
    expect(mapDbError({ code, message })).toMatchObject({ code: appCode, detail });
  });
  it('the vehicle limit is a plan_limit naming the key', () => {
    expect(mapDbError({ code: '53400', message: 'plan limit reached: max_shuttle_vehicles (3)' })).toMatchObject({ code: 'plan_limit', detail: 'max_shuttle_vehicles' });
  });
});

const act = { sessionId: ID, expectedState: 'ready', key: 'press-1' };

describe('S3 schemas (mirror shuttle_* action inputs, migration 0076)', () => {
  it('an action needs a session, a known expected state and a key', () => {
    expect(sessionActionSchema.safeParse(act).success).toBe(true);
    expect(sessionActionSchema.safeParse({ ...act, expectedState: 'flying' }).success).toBe(false);
    expect(sessionActionSchema.safeParse({ ...act, key: ' ' }).success).toBe(false);
    expect(sessionActionSchema.safeParse({ ...act, companyId: ID }).success).toBe(false);
    expect(sessionActionSchema.safeParse({ sessionId: ID, key: 'k' }).success).toBe(false);
  });
  it('arrive accepts an ISO time with offset and a reason; out of service needs a 3 to 300 character reason', () => {
    expect(arriveSchema.safeParse({ ...act, expectedState: 'in_transit' }).success).toBe(true);
    expect(arriveSchema.safeParse({ ...act, expectedState: 'in_transit', occurredAt: '2026-12-01T10:00:00+02:00', reason: 'forgot to press' }).success).toBe(true);
    expect(arriveSchema.safeParse({ ...act, expectedState: 'in_transit', occurredAt: 'yesterday' }).success).toBe(false);
    expect(arriveSchema.safeParse({ ...act, expectedState: 'in_transit', reason: 'x' }).success).toBe(false);
    expect(outOfServiceSchema.safeParse({ ...act, reason: 'flat tyre' }).success).toBe(true);
    expect(outOfServiceSchema.safeParse({ ...act, reason: 'x' }).success).toBe(false);
    expect(outOfServiceSchema.safeParse(act).success).toBe(false);
  });
});

describe('S3 service: every action needs shuttle.operate, the detail needs shuttle.read', () => {
  it('a reader or a configurer cannot move a bus', async () => {
    const r = repo();
    const s = makeShuttleService(r);
    for (const who of [tenantCtx(['shuttle.read']), tenantCtx(['shuttle.config']), tenantCtx(['shuttle.drive'])]) {
      await expect(s.openLoading(who, act)).rejects.toMatchObject({ code: 'forbidden' });
      await expect(s.depart(who, { ...act, expectedState: 'loading' })).rejects.toMatchObject({ code: 'forbidden' });
      await expect(s.endSession(who, act)).rejects.toMatchObject({ code: 'forbidden' });
    }
    expect(r.openLoading).not.toHaveBeenCalled();
    expect(r.depart).not.toHaveBeenCalled();
    await expect(s.vehicleDetail(tenantCtx(['shuttle.drive']), ID)).rejects.toMatchObject({ code: 'forbidden' });
  });
  it('an operator runs the whole cycle and bad input stops before the repository', async () => {
    const r = repo();
    const s = makeShuttleService(r);
    const op = tenantCtx(['shuttle.read', 'shuttle.operate']);
    await expect(s.openLoading(op, act)).resolves.toMatchObject({ state: 'loading' });
    await s.closeLoading(op, { ...act, expectedState: 'loading' });
    await s.depart(op, { ...act, expectedState: 'loading' });
    await s.arrive(op, { ...act, expectedState: 'in_transit' });
    await s.setOutOfService(op, { ...act, reason: 'flat tyre' });
    await s.returnToService(op, { ...act, expectedState: 'out_of_service' });
    await s.endSession(op, act);
    await expect(s.vehicleDetail(op, ID)).resolves.toBeTruthy();
    await expect(s.setOutOfService(op, { ...act, reason: 'x' })).rejects.toMatchObject({ code: 'validation' });
    await expect(s.arrive(op, { ...act, expectedState: 'in_transit', occurredAt: 'nope' })).rejects.toMatchObject({ code: 'validation' });
    await expect(s.vehicleDetail(op, 'nope')).rejects.toMatchObject({ code: 'validation' });
    expect(r.setOutOfService).toHaveBeenCalledTimes(1);
  });
});

describe('S3 repository: rpc arguments and mapping', () => {
  it('sends the expected state and key, nothing about a company', async () => {
    const { db, calls } = fakeDb({ data: { state: 'in_transit', replayed: true } });
    const ctx = tenantCtx(['shuttle.operate'], { db });
    const out = await shuttleRepository.depart(ctx, sessionActionSchema.parse({ ...act, expectedState: 'loading' }));
    expect(out).toMatchObject({ state: 'in_transit', replayed: true });
    expect(calls[0]!.target).toBe('rpc:shuttle_depart');
    expect(opsOf(calls[0]!, 'args')[0]![0]).toEqual({ p_session: ID, p_expected_state: 'loading', p_key: 'press-1' });
    const a = fakeDb({ data: { state: 'arrived', late: true } });
    await shuttleRepository.arrive(tenantCtx(['shuttle.operate'], { db: a.db }), arriveSchema.parse({ ...act, expectedState: 'in_transit', occurredAt: '2026-12-01T10:00:00Z', reason: 'forgot to press' }));
    expect(opsOf(a.calls[0]!, 'args')[0]![0]).toEqual({ p_session: ID, p_expected_state: 'in_transit', p_key: 'press-1', p_occurred_at: '2026-12-01T10:00:00Z', p_reason: 'forgot to press' });
    const b = fakeDb({ data: { state: 'arrived' } });
    await shuttleRepository.arrive(tenantCtx(['shuttle.operate'], { db: b.db }), arriveSchema.parse({ ...act, expectedState: 'in_transit' }));
    expect(opsOf(b.calls[0]!, 'args')[0]![0]).toMatchObject({ p_occurred_at: null, p_reason: null });
  });
  it('maps the detail jsonb', () => {
    const d = toVehicleDetail({
      session: { id: ID, state: 'arrived', station_pos: 1, station_name: 'Mid', capacity: 12, out_of_service_from: null, day_id: ID, day_status: 'open', service_date: '2026-12-01', bus_id: B1, plate: 'P-1', driver_id: D1, driver_name: 'Ali' },
      run: { id: ID, run_no: 2, direction: 'backward', status: 'active' }, stations: ['Port', 'Mid', 'Campus'],
      visit: { id: ID, station_pos: 1, arrived_at: 'a', loading_started_at: null, loading_closed_at: null, late_recorded: true },
      leg: { id: ID, seq: 2, from_pos: 0, to_pos: 1, departed_at: 'd', overdue: true },
      legs: [{ seq: 1, status: 'arrived', departed_at: 'd', arrived_at: 'e', run_no: 1, direction: 'forward', from_name: 'A', to_name: 'B' }],
      events: [{ kind: 'leg.arrived', at: 't', actor_role: 'driver', reason: 'late' }],
    });
    expect(d.session).toMatchObject({ state: 'arrived', plate: 'P-1', driverName: 'Ali', dayStatus: 'open' });
    expect(d.run).toEqual({ id: ID, runNo: 2, direction: 'backward', status: 'active' });
    expect(d.visit?.lateRecorded).toBe(true);
    expect(d.leg).toMatchObject({ overdue: true, fromPos: 0 });
    expect(d.legs[0]).toMatchObject({ fromName: 'A', status: 'arrived' });
    expect(d.events[0]).toEqual({ kind: 'leg.arrived', at: 't', actorRole: 'driver', reason: 'late' });
    expect(toVehicleDetail({ session: { id: ID }, run: {}, visit: null, leg: null }).visit).toBeNull();
    expect(toActionResult({ state: 'loading', reversed: true })).toEqual({ state: 'loading', replayed: false, reversed: true, late: false });
  });
});

describe('mapDbError: shuttle leg messages (migration 0076)', () => {
  it.each([
    ['P0001', 'stale state: loading', 'conflict', 'shuttle_stale_state'],
    ['23514', 'action not allowed in state in_transit', 'business_rule', 'shuttle_action_not_allowed'],
    ['22023', 'invalid arrival time', 'validation', 'shuttle_invalid_arrival'],
    ['22023', 'idempotency key already used by another action', 'validation', 'shuttle_key_reused'],
    ['23514', 'nothing ahead of the last station', 'business_rule', 'shuttle_end_of_run'],
    ['23514', 'day is not open', 'business_rule', 'shuttle_day_not_open'],
  ])('%s %s', (code, message, appCode, detail) => {
    expect(mapDbError({ code, message })).toMatchObject({ code: appCode, detail });
  });
  it('a late arrival without a reason is a field error on reason', () => {
    expect(mapDbError({ code: '22023', message: 'reason required' })).toMatchObject({ code: 'validation', fields: { reason: 'reason_required' } });
  });
});


describe('S4d: schemas', () => {
  const k = { bookingId: ID, key: 'k-1' };
  it('decide accepts confirm and reject, with an optional reason', () => {
    expect(decideSchema.safeParse({ ...k, decision: 'confirm' }).success).toBe(true);
    expect(decideSchema.safeParse({ ...k, decision: 'reject', reason: 'Bus is full' }).success).toBe(true);
    expect(decideSchema.safeParse({ ...k, decision: 'cancel' }).success).toBe(false);
    expect(decideSchema.safeParse({ ...k, decision: 'reject', reason: 'x' }).success).toBe(false);
  });
  it('cancel needs a reason, and nothing accepts a company id', () => {
    expect(cancelBookingSchema.safeParse({ ...k }).success).toBe(false);
    expect(cancelBookingSchema.safeParse({ ...k, reason: 'Customer called' }).success).toBe(true);
    expect(decideSchema.safeParse({ ...k, decision: 'confirm', companyId: ID }).success).toBe(false);
    expect(walkInSchema.safeParse({ sessionId: ID, toPos: 2, seats: 1, key: 'k', companyId: ID }).success).toBe(false);
  });
  it('walk-in bounds the destination and the seats', () => {
    const w = { sessionId: ID, toPos: 2, seats: 1, key: 'k-1' };
    expect(walkInSchema.safeParse(w).success).toBe(true);
    expect(walkInSchema.safeParse({ ...w, toPos: 0 }).success).toBe(false);
    expect(walkInSchema.safeParse({ ...w, seats: 0 }).success).toBe(false);
    expect(walkInSchema.safeParse({ ...w, seats: 21 }).success).toBe(false);
    expect(walkInSchema.safeParse({ ...w, seats: 1.5 }).success).toBe(false);
    expect(walkInSchema.safeParse({ ...w, key: '' }).success).toBe(false);
  });
});

describe('S4d: service authorization (permission first, then validation, then the database)', () => {
  const d = { bookingId: ID, decision: 'confirm', key: 'k-1' };
  it('confirm / reject / cancel need shuttle.confirm', async () => {
    const r = repo();
    const svc2 = makeShuttleService(r);
    await expect(svc2.decide(tenantCtx(['shuttle.read', 'shuttle.operate']), d)).rejects.toMatchObject({ code: 'forbidden' });
    await expect(svc2.cancelBooking(tenantCtx(['shuttle.read']), { bookingId: ID, key: 'k', reason: 'because' })).rejects.toMatchObject({ code: 'forbidden' });
    expect(r.decide).not.toHaveBeenCalled();
    await svc2.decide(tenantCtx(['shuttle.confirm']), d);
    expect(r.decide).toHaveBeenCalledTimes(1);
  });
  it('a walk-in needs shuttle.operate; booking staff (confirm only) is refused', async () => {
    const r = repo();
    const svc2 = makeShuttleService(r);
    await expect(svc2.addWalkIn(tenantCtx(['shuttle.read', 'shuttle.confirm']), { sessionId: ID, toPos: 1, seats: 1, key: 'k' })).rejects.toMatchObject({ code: 'forbidden' });
    await svc2.addWalkIn(tenantCtx(['shuttle.operate']), { sessionId: ID, toPos: 1, seats: 1, key: 'k' });
    expect(r.addWalkIn).toHaveBeenCalledTimes(1);
  });
  it('reading the board needs shuttle.read and a bad id never reaches the repository', async () => {
    const r = repo();
    const svc2 = makeShuttleService(r);
    await expect(svc2.requestsBoard(tenantCtx([]), { serviceId: ID })).rejects.toMatchObject({ code: 'forbidden' });
    await expect(svc2.requestsBoard(tenantCtx(['shuttle.read']), { serviceId: 'nope' })).rejects.toBeInstanceOf(AppError);
    await expect(svc2.runBookings(tenantCtx(['shuttle.read']), 'nope')).rejects.toBeInstanceOf(AppError);
    expect(r.requestsBoard).not.toHaveBeenCalled();
    expect(r.runBookings).not.toHaveBeenCalled();
  });
});

describe('S4d: database answers', () => {
  it('maps the board, keeping a hidden phone null and an empty day empty', () => {
    const b = toRequestsBoard({
      service_date: '2026-12-01', pending: 1, can_see_phone: false, day: { id: ID, status: 'open', service_name: 'Campus', request_ttl_minutes: 15, allow_walk_in: false },
      runs: [{ run_id: ID, run_no: 1, direction: 'forward', run_status: 'active', session_id: S1, bus_state: 'loading', plate: 'A-1', driver_name: 'Sam', capacity: 3, current_pos: 0, current_name: 'Campus',
        accepting: true, reason: null, first_pos: 0, pending: 1, hops: [{ pos: 0, from_name: 'Campus', to_name: 'Port', free: 2, taken: 1 }],
        bookings: [{ id: S2, status: 'requested', source: 'request', seats: 2, from_pos: 0, to_pos: 1, from_name: 'Campus', to_name: 'Port', customer_name: 'Lina', customer_phone: null,
          requested_at: '2026-12-01T08:00:00Z', free_on_span: 1, fits: false, can_board: true, live_tickets: 0 }] }],
    });
    expect(b.canSeePhone).toBe(false);
    expect(b.day?.requestTtlMinutes).toBe(15);
    expect(b.day?.allowWalkIn).toBe(false);
    expect(toVehicleDetail({ session: { id: ID, walk_in_allowed: true }, run: {} }).session.walkInAllowed).toBe(true);
    expect(toVehicleDetail({ session: { id: ID }, run: {} }).session.walkInAllowed).toBe(false);
    expect(b.runs[0]!.hops[0]).toMatchObject({ free: 2, taken: 1 });
    expect(b.runs[0]!.bookings[0]).toMatchObject({ customerPhone: null, fits: false, canBoard: true, freeOnSpan: 1, liveTickets: 0, decidedByName: null });
    expect(toRequestsBoard({ service_date: '2026-12-01', day: null, runs: [], pending: 0 })).toMatchObject({ day: null, runs: [], pending: 0 });
  });
  it('maps a decision and both walk-in answers', () => {
    expect(toDecisionResult({ outcome: 'already_processed', booking_id: ID, status: 'confirmed', replayed: false, decided_by_name: 'Mona', decided_at: '2026-12-01T08:01:00Z' }))
      .toMatchObject({ outcome: 'already_processed', decidedByName: 'Mona', replayed: false });
    expect(toWalkInResult({ outcome: 'confirmed', booking_id: ID, seats: 2, to_name: 'Port', replayed: false })).toMatchObject({ outcome: 'confirmed', seats: 2, toName: 'Port', freeSeats: null });
    expect(toWalkInResult({ outcome: 'no_capacity', free_seats: 1, seats: 2, replayed: false })).toMatchObject({ outcome: 'no_capacity', freeSeats: 1, bookingId: null });
  });
});
