import { z } from 'zod';

const id = z.string().uuid();
const text = (min: number, max: number) => z.string().trim().min(min).max(max);

/** The customer is the signed-in user and the company comes from the run row inside the database: neither is accepted from the browser. */
export const serviceIdSchema = id;
export const requestSchema = z.strictObject({
  runId: id, fromPos: z.number().int().min(0).max(199), toPos: z.number().int().min(1).max(200), seats: z.number().int().min(1).max(20),
  fullName: text(2, 120), phone: text(5, 30), key: text(1, 100),
}).refine((v) => v.toPos > v.fromPos, { path: ['toPos'], message: 'must_be_after_boarding' });
export type RequestInput = z.output<typeof requestSchema>;
export const cancelMineSchema = z.strictObject({ bookingId: id, key: text(1, 100) });
export type CancelMineInput = z.output<typeof cancelMineSchema>;
export const bookingIdSchema = id;
