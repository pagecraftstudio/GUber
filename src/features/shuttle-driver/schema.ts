import { z } from 'zod';
import { idSchema, text } from '@/lib/validation/common';

/**
 * Inputs of the driver layer. Strict objects: an unknown key (a smuggled company id, for example) is refused. Nothing here names a company;
 * the database derives it from the session / boarding row. The key makes a double tap harmless.
 */
const key = text(1, 100);
export { sessionActionSchema, arriveSchema, walkInSchema } from '@/features/shuttle/schema';

export const boardTicketSchema = z.strictObject({ sessionId: idSchema, code: text(1, 200), key });
export type BoardTicketInput = z.output<typeof boardTicketSchema>;

export const boardWalkInSchema = z.strictObject({ sessionId: idSchema, bookingId: idSchema, key });
export type BoardWalkInInput = z.output<typeof boardWalkInSchema>;

/** `boardingIds` omitted = everyone due at this station. A list is capped and may not repeat an id. */
export const alightSchema = z.strictObject({
  sessionId: idSchema,
  boardingIds: z.array(idSchema).min(1).max(100).refine((a) => new Set(a.map((x) => x.toLowerCase())).size === a.length, 'duplicate_ids').optional(),
  key,
});
export type AlightInput = z.output<typeof alightSchema>;

export const closeAboardSchema = z.strictObject({ sessionId: idSchema, reason: text(3, 300), key });
export type CloseAboardInput = z.output<typeof closeAboardSchema>;

export const voidBoardingSchema = z.strictObject({ boardingId: idSchema, reason: text(3, 300), key });
export type VoidBoardingInput = z.output<typeof voidBoardingSchema>;

export const identitySchema = z.strictObject({ sessionId: idSchema, code: text(1, 200) });
export type IdentityInput = z.output<typeof identitySchema>;
