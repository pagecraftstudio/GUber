import 'server-only';
import { unstable_cache } from 'next/cache';
import { createClient } from '@supabase/supabase-js';
import { getEnv } from '@/lib/env';
import { isRouteSlug, parseRouteList, parseRouteTrips, type RouteListItem, type RouteTrip } from './schema';

const anon = () => {
  const env = getEnv();
  return createClient(env.NEXT_PUBLIC_SUPABASE_URL, env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY, { auth: { persistSession: false, autoRefreshToken: false } });
};

/** Upcoming trips of one route, 60 s cache per slug. [] = no bookable trip = the page is a 404. A database error THROWS (error page, not a false 404 that Google would act on). */
export const getRouteTrips = unstable_cache(async (slug: string): Promise<RouteTrip[]> => {
  if (!isRouteSlug(slug)) return [];
  const { data, error } = await anon().rpc('public_route_page', { p_slug: slug, p_limit: 30 });
  if (error) throw new Error(`public_route_page failed (${error.code ?? 'unknown'})`);
  return parseRouteTrips(data);
}, ['route-page'], { revalidate: 60 });

/** Routes with service now, 60 s cache. A database error THROWS (a university page must not turn into a false 404 that Google would act on). */
export const getRouteListOrThrow = unstable_cache(async (): Promise<RouteListItem[]> => {
  const { data, error } = await anon().rpc('public_route_pages', { p_limit: 200 });
  if (error) throw new Error(`public_route_pages failed (${error.code ?? 'unknown'})`);
  return parseRouteList(data);
}, ['route-list'], { revalidate: 60 });

/** Same list for the sitemap and the home links: a failure gives [] (no list), never an error. */
export const getRouteList = async (): Promise<RouteListItem[]> => { try { return await getRouteListOrThrow(); } catch { return []; } };
