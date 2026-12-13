import { z } from 'zod';

/** Same character set as app_private.place_key (0104): a-z, 0-9, Arabic letters/digits and "-". Anything else is not a route slug. */
export const ROUTE_SLUG_RE = /^[a-z0-9ء-ي٠-٩]+(?:-[a-z0-9ء-ي٠-٩]+)*$/;
export const isRouteSlug = (s: string): boolean => s.length <= 200 && s.includes('-to-') && ROUTE_SLUG_RE.test(s);

/** One upcoming trip on a route (public_route_page, 0104). Allow-list: zod strips any column added to the RPC later. */
const placeNames = { origin_ar: z.string().nullable().default(null), origin_en: z.string().nullable().default(null), destination_ar: z.string().nullable().default(null), destination_en: z.string().nullable().default(null) };
/** Both ends are known places, so the page exists in Arabic and English. */
export const isBilingual = (r: { origin_ar: string | null; origin_en: string | null; destination_ar: string | null; destination_en: string | null }): boolean =>
  !!(r.origin_ar && r.origin_en && r.destination_ar && r.destination_en);

export const routeTripSchema = z.object({
  route_slug: z.string().refine(isRouteSlug), ...placeNames,
  company_name: z.string(), company_slug: z.string().regex(/^[a-z0-9](-?[a-z0-9])*$/),
  origin_name: z.string(), destination_name: z.string(), departure_at: z.string(), timezone: z.string(),
  price: z.union([z.number(), z.string().regex(/^\d+(\.\d+)?$/)]).transform(Number), currency: z.string().length(3),
});
export type RouteTrip = z.infer<typeof routeTripSchema>;

/** One route that has service now (public_route_pages, 0104). */
export const routeListItemSchema = z.object({
  slug: z.string().refine(isRouteSlug), origin_name: z.string(), destination_name: z.string(), ...placeNames,
  company_count: z.number().int(), next_departure: z.string(),
  destination_slug: z.string().nullable().default(null), destination_kind: z.string().nullable().default(null), // set only when both ends are known places (0109)
});
export type RouteListItem = z.infer<typeof routeListItemSchema>;

const parseRows = <T>(schema: z.ZodType<T>, data: unknown): T[] =>
  (Array.isArray(data) ? data : []).flatMap((r) => { const p = schema.safeParse(r); return p.success ? [p.data] : []; });
export const parseRouteTrips = (d: unknown) => parseRows(routeTripSchema, d);
export const parseRouteList = (d: unknown) => parseRows(routeListItemSchema, d);
