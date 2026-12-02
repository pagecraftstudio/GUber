import { z } from 'zod';
import { idSchema, text } from '@/lib/validation/common';

/** No company id anywhere: the database derives it from the session / booking row. The key makes a double tap harmless; the reason is 3..300 characters like the RPCs. */
const key = text(1, 100);
const reason = text(3, 300);

export const replaceDriverSchema = z.strictObject({ sessionId: idSchema, newDriverId: idSchema, reason, key });
export type ReplaceDriverInput = z.output<typeof replaceDriverSchema>;
export const replaceVehicleSchema = z.strictObject({ sessionId: idSchema, newBusId: idSchema, reason, key });
export type ReplaceVehicleInput = z.output<typeof replaceVehicleSchema>;
export const haltSchema = z.strictObject({ sessionId: idSchema, reason, key });
export type HaltInput = z.output<typeof haltSchema>;
export const moveBookingSchema = z.strictObject({ bookingId: idSchema, toRunId: idSchema, reason, key });
export type MoveBookingInput = z.output<typeof moveBookingSchema>;
export const historyQuerySchema = z.array(idSchema).max(200);
