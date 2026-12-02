import { z } from 'zod';
import { idSchema, text } from '@/lib/validation/common';
import { METHODS } from './types';

/** No company id: the database derives it from the day row. Mirrors shuttle_reconcile_day: amount 0..10,000,000, two decimals, one line per (collector, method). */
const amount = z.number().finite().min(0).max(10_000_000).refine((v) => Math.abs(v * 100 - Math.round(v * 100)) < 1e-6, 'max_two_decimals');

export const dayIdSchema = idSchema;
export const reconcileSchema = z.strictObject({
  dayId: idSchema,
  declared: z.array(z.strictObject({ collectorId: idSchema.nullable(), method: z.enum(METHODS), amount })).max(500)
    .refine((l) => new Set(l.map((x) => `${x.collectorId ?? ''}|${x.method}`)).size === l.length, 'duplicate_declaration'),
  note: text(3, 300).optional(),
});
export type ReconcileInput = z.output<typeof reconcileSchema>;
