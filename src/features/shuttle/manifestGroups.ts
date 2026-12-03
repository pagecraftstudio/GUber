import type { BoardBooking, BoardRun } from './types';

/** Where a passenger is on this run, from the staff's point of view. Requests, rejected, expired, cancelled and no-show bookings are not on the manifest. */
export type ManifestPhase = 'waiting' | 'alighting' | 'onboard' | 'alighted';
export type ManifestGroup = { phase: ManifestPhase; stationName: string; bookings: BoardBooking[]; seats: number };

const phaseOf = (b: BoardBooking, run: BoardRun): ManifestPhase | null => {
  if (b.status === 'confirmed') return 'waiting';
  if (b.status === 'completed') return 'alighted';
  if (b.status !== 'boarded') return null;
  return run.busState === 'arrived' && b.toPos === run.currentPos ? 'alighting' : 'onboard'; // only a bus standing at the passenger's station is "alighting"
};

/** waiting: grouped by the station they board at; onboard / alighting / alighted: by the station they get off at. Stations in route order, groups in phase order. */
export function manifestGroups(run: BoardRun): ManifestGroup[] {
  const order: ManifestPhase[] = ['alighting', 'onboard', 'waiting', 'alighted'];
  const map = new Map<string, ManifestGroup & { pos: number }>();
  for (const b of run.bookings) {
    const phase = phaseOf(b, run);
    if (!phase) continue;
    const pos = phase === 'waiting' ? b.fromPos : b.toPos;
    const key = `${phase}:${pos}`;
    const g = map.get(key) ?? { phase, pos, stationName: phase === 'waiting' ? b.fromName : b.toName, bookings: [], seats: 0 };
    g.bookings.push(b); g.seats += b.seats;
    map.set(key, g);
  }
  return [...map.values()].sort((a, b) => order.indexOf(a.phase) - order.indexOf(b.phase) || a.pos - b.pos).map(({ pos: _p, ...g }) => g);
}

/** Seats on the bus right now (boarded, not yet alighted) and seats still expected to board. */
export const manifestTotals = (run: BoardRun) => ({
  onboard: run.bookings.filter((b) => b.status === 'boarded').reduce((n, b) => n + b.seats, 0),
  waiting: run.bookings.filter((b) => b.status === 'confirmed').reduce((n, b) => n + b.seats, 0),
});
