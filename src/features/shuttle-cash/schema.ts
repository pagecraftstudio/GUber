import { z } from 'zod';
import { dateOnlySchema, idSchema, text } from '@/lib/validation/common';
import { PAYMENT_METHODS } from './types';

/** No company id anywhere: the database derives it from the booking / payment / session row. The key makes a double tap harmless. */
const key = text(1, 100);
/** Mirrors shuttle_collect_payment: > 0, <= 100000, two decimals at most. */
const amount = z.number().finite().gt(0).max(100000).refine((v) => Math.abs(v * 100 - Math.round(v * 100)) < 1e-6, 'max_two_decimals');

export const collectSchema = z.strictObject({ bookingId: idSchema, amount, method: z.enum(PAYMENT_METHODS), key, override: z.boolean().optional() });
export type CollectInput = z.output<typeof collectSchema>;

export const voidPaymentSchema = z.strictObject({ paymentId: idSchema, reason: text(3, 300), key });
export type VoidPaymentInput = z.output<typeof voidPaymentSchema>;

export const unpaidQuerySchema = z.strictObject({ serviceId: idSchema, date: dateOnlySchema.optional() });
export type UnpaidQuery = z.output<typeof unpaidQuerySchema>;
