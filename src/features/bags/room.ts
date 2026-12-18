/** Bag room of one trip as the booking forms show it (read-only hint; the database triggers stay the only enforcement). */
export type BagRoom = { maxPerPassenger: number; bagsLeft: number };
type Row = { trip_id: string; max_bags_per_passenger: number; bags_left: number };

export const toBagRooms = (rows: unknown): Record<string, BagRoom> => {
  const out: Record<string, BagRoom> = {};
  for (const r of Array.isArray(rows) ? (rows as Row[]) : []) out[r.trip_id] = { maxPerPassenger: r.max_bags_per_passenger, bagsLeft: r.bags_left };
  return out;
};

/** Empty string when the room is unknown, so a missing row never blocks or confuses the form. */
export function bagRoomText(lang: 'en' | 'ar', room: BagRoom | undefined): string {
  if (!room) return '';
  const none = room.maxPerPassenger <= 0 || room.bagsLeft <= 0;
  if (lang === 'ar') return none ? 'مفيش مكان للشنط على الرحلة دي' : `لحد ${room.maxPerPassenger} شنطة للمقعد، وفاضل ${room.bagsLeft} شنطة`;
  return none ? 'No bag space on this trip' : `Up to ${room.maxPerPassenger} per seat, ${room.bagsLeft} bags left`;
}

/** The most bags one booking of `seats` seats can carry here (for the input's max). */
export const bagLimit = (room: BagRoom | undefined, seats: number, hardMax: number): number =>
  room ? Math.max(0, Math.min(hardMax, room.maxPerPassenger * Math.max(seats, 1), room.bagsLeft)) : hardMax;
