import { z } from 'zod';
import { pageQuerySchema } from '@/lib/db/pagination';
import { BAG_PRICE_ISSUE, bagFields, bagOnlyNeedsPrice } from '@/features/bags/schema';
import { atLeastOneField, idSchema, instantSchema, moneySchema, optionalText } from '@/lib/validation/common';

const capacity = z.number().int().min(1).max(100);
const statusEnum = z.enum(['draft', 'scheduled', 'boarding', 'in_progress', 'completed', 'cancelled']);

/**
 * Phase 4 creates trips as DRAFT only. There is no `status`, `seatsBooked`, `blockedUntil`, `bufferMinutes` or
 * `templateId` field: status changes are a Phase 5 state machine, and the other three are database-owned.
 * Drafts are not subject to bus/driver overlap checks (the DB applies those once a trip goes live).
 */
export const tripCreateSchema = z
  .strictObject({
    routeId: idSchema,
    busId: idSchema.nullable().optional(),
    driverId: idSchema.nullable().optional(),
    departureAt: instantSchema,
    arrivalAt: instantSchema,
    price: moneySchema,
    capacity,
    notes: optionalText(1000),
  })
  .refine((v) => Date.parse(v.arrivalAt) > Date.parse(v.departureAt), { path: ['arrivalAt'], message: 'must_be_after_departure' });
export type TripCreate = z.output<typeof tripCreateSchema>;

/**
 * Go-and-return: the outbound trip (price = go only, roundTripPrice = go + return) plus 1..10 RETURN OPTIONS. Each option is a
 * separate trip on the return route with its own times; price = return only. Bus/driver/capacity default to the outbound's.
 * No outbound id or status is accepted: the database links the trips in one transaction.
 */
export const returnOptionSchema = z
  .strictObject({ routeId: idSchema, departureAt: instantSchema, arrivalAt: instantSchema, price: moneySchema })
  .refine((v) => Date.parse(v.arrivalAt) > Date.parse(v.departureAt), { path: ['arrivalAt'], message: 'must_be_after_departure' });
export const tripWithReturnsSchema = z
  .strictObject({
    routeId: idSchema,
    busId: idSchema.nullable().optional(),
    driverId: idSchema.nullable().optional(),
    departureAt: instantSchema,
    arrivalAt: instantSchema,
    price: moneySchema,
    roundTripPrice: moneySchema,
    capacity,
    notes: optionalText(1000),
    returns: z.array(returnOptionSchema).min(1).max(10),
  })
  .refine((v) => Date.parse(v.arrivalAt) > Date.parse(v.departureAt), { path: ['arrivalAt'], message: 'must_be_after_departure' })
  .refine((v) => v.returns.every((r) => Date.parse(r.departureAt) >= Date.parse(v.arrivalAt)), { path: ['returns'], message: 'return_before_outbound_arrival' });
export type TripWithReturnsCreate = z.output<typeof tripWithReturnsSchema>;

export const tripUpdateSchema = atLeastOneField(
  z.strictObject({
    routeId: idSchema.optional(),
    busId: idSchema.nullable().optional(),
    driverId: idSchema.nullable().optional(),
    departureAt: instantSchema.optional(),
    arrivalAt: instantSchema.optional(),
    price: moneySchema.optional(),
    capacity: capacity.optional(),
    notes: optionalText(1000),
    bagCapacity: bagFields.bagCapacity.optional(),
    maxBagsPerPassenger: bagFields.maxBagsPerPassenger.optional(),
    bagOnlyEnabled: bagFields.bagOnlyEnabled.optional(),
    bagOnlyPrice: bagFields.bagOnlyPrice.optional(),
  }),
).refine(bagOnlyNeedsPrice, BAG_PRICE_ISSUE).refine((v) => v.departureAt === undefined || v.arrivalAt === undefined || Date.parse(v.arrivalAt) > Date.parse(v.departureAt), {
  path: ['arrivalAt'],
  message: 'must_be_after_departure',
});
export type TripUpdate = z.output<typeof tripUpdateSchema>;

export const tripListSchema = pageQuerySchema.extend({
  status: statusEnum.optional(),
  routeId: idSchema.optional(),
  busId: idSchema.optional(),
  driverId: idSchema.optional(),
  from: instantSchema.optional(), // departure_at >= from
  to: instantSchema.optional(), // departure_at < to
  /** 'regular' = generated from a regular-trip template, 'manual' = added one by one. */
  source: z.enum(['regular', 'manual']).optional(),
  dir: z.enum(['asc', 'desc']).default('asc'),
});
export type TripListQuery = z.output<typeof tripListSchema>;

/** Status changes go through the state machine RPC only. The company comes from the trip, never from input. */
export const tripTransitionSchema = z
  .strictObject({ tripId: idSchema, to: statusEnum, reason: optionalText(500) });
export type TripTransitionInput = z.output<typeof tripTransitionSchema>;
