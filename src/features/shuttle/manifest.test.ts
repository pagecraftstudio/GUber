import { describe, expect, it } from 'vitest';
import { manifestGroups, manifestTotals } from './manifestGroups';
import type { BoardBooking, BoardRun } from './types';

let n = 0;
const bk = (o: Partial<BoardBooking>): BoardBooking => ({ id: `b${++n}`, status: 'confirmed', source: 'request', seats: 1, fromPos: 0, toPos: 2, fromName: 'A', toName: 'C', customerName: 'X', customerPhone: null,
  requestedAt: '', expiresAt: null, decidedAt: null, cancelledAt: null, decidedByName: null, cancelledByName: null, freeOnSpan: 0, fits: true, canBoard: true, liveTickets: 1, ...o });
const run = (o: Partial<BoardRun>, bookings: BoardBooking[]): BoardRun => ({ runId: 'r', runNo: 1, direction: 'forward', runStatus: 'active', sessionId: 's', busState: 'loading', plate: 'P', driverName: 'D',
  capacity: 10, currentPos: 0, currentName: 'A', accepting: true, reason: null, firstPos: 0, pending: 0, hops: [], bookings, ...o });

describe('manifestGroups', () => {
  it('leaves out everything that is not a passenger on this run', () => {
    const r = run({}, (['requested', 'rejected', 'expired', 'cancelled', 'no_show'] as const).map((status) => bk({ status })));
    expect(manifestGroups(r)).toEqual([]);
  });
  it('groups waiting by boarding station and the rest by getting-off station, in route order', () => {
    const r = run({ busState: 'in_transit', currentPos: 1 }, [
      bk({ status: 'confirmed', fromPos: 2, fromName: 'C', toPos: 3, toName: 'D', seats: 2 }), bk({ status: 'confirmed', fromPos: 1, fromName: 'B', toPos: 3, toName: 'D' }),
      bk({ status: 'boarded', toPos: 3, toName: 'D' }), bk({ status: 'boarded', toPos: 2, toName: 'C', seats: 3 }), bk({ status: 'completed', toPos: 1, toName: 'B' }),
    ]);
    expect(manifestGroups(r).map((g) => `${g.phase}:${g.stationName}:${g.seats}`)).toEqual(['onboard:C:3', 'onboard:D:1', 'waiting:B:1', 'waiting:C:2', 'alighted:B:1']);
  });
  it('only a bus standing at the passenger\'s station makes them "alighting"', () => {
    const b = [bk({ status: 'boarded', toPos: 2, toName: 'C' }), bk({ status: 'boarded', toPos: 3, toName: 'D' })];
    expect(manifestGroups(run({ busState: 'arrived', currentPos: 2 }, b)).map((g) => `${g.phase}:${g.stationName}`)).toEqual(['alighting:C', 'onboard:D']);
    expect(manifestGroups(run({ busState: 'in_transit', currentPos: 2 }, b)).map((g) => g.phase)).toEqual(['onboard', 'onboard']);
  });
  it('totals count seats, not bookings', () => {
    const r = run({}, [bk({ status: 'boarded', seats: 2 }), bk({ status: 'boarded', seats: 1 }), bk({ status: 'confirmed', seats: 3 }), bk({ status: 'completed', seats: 4 })]);
    expect(manifestTotals(r)).toEqual({ onboard: 3, waiting: 3 });
  });
});
