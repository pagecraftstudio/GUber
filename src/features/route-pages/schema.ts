import { z } from 'zod';

/** Same character set as app_private.place_key (0104): a-z, 0-9, Arabic letters/digits and "-". Anything else is not a route slug. */
export const ROUTE_SLUG_RE = /^[a-z0-9ء-ي٠-٩]+(?:-[a-z0-9ء-ي٠-٩]+)*$/;
export const isRouteSlug = (s: string): boolean => s.length <= 200 && s.includes('-to-') && ROUTE_SLUG_RE.test(s);

/** One upcoming trip on a route (public_route_page, 0104). Allow-list: zod strips any column added to the RPC later. */
export const routeTripSchema = z.object({
  company_name: z.string(), company_slug: z.string().regex(/^[a-z0-9](-?[a-z0-9])*$/),
  origin_name: z.string(), destination_name: z.string(), departure_at: z.string(), timezone: z.string(),
  price: z.union([z.number(), z.string().regex(/^\d+(\.\d+)?$/)]).transform(Number), currency: z.string().length(3),
});
export type RouteTrip = z.infer<typeof routeTripSchema>;

/** One route that has service now (public_route_pages, 0104). */
export const routeListItemSchema = z.object({
  slug: z.string().refine(isRouteSlug), origin_name: z.string(), destination_name: z.string(),
  company_count: z.number().int(), next_departure: z.string(),
});
export type RouteListItem = z.infer<typeof routeListItemSchema>;

const parseRows = <T>(schema: z.ZodType<T>, data: unknown): T[] =>
  (Array.isArray(data) ? data : []).flatMap((r) => { const p = schema.safeParse(r); return p.success ? [p.data] : []; });
export const parseRouteTrips = (d: unknown) => parseRows(routeTripSchema, d);
export const parseRouteList = (d: unknown) => parseRows(routeListItemSchema, d);
