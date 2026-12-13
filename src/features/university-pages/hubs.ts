import { isBilingual, type RouteListItem } from '@/features/route-pages/schema';

export const UNIVERSITY_SLUG_RE = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;
export interface HubOrigin { routeSlug: string; ar: string; en: string; companies: number }
export interface UniversityHub { slug: string; ar: string; en: string; origins: HubOrigin[] }

/** One hub per university that has a route with service now (route list, 0109). No route = no hub (quality gate, same as route pages). */
export function universityHubs(routes: RouteListItem[]): UniversityHub[] {
  const hubs = new Map<string, UniversityHub>();
  for (const r of routes) {
    if (r.destination_kind !== 'university' || !r.destination_slug || !isBilingual(r)) continue;
    const hub = hubs.get(r.destination_slug) ?? { slug: r.destination_slug, ar: r.destination_ar!, en: r.destination_en!, origins: [] };
    hub.origins.push({ routeSlug: r.slug, ar: r.origin_ar!, en: r.origin_en!, companies: r.company_count });
    hubs.set(r.destination_slug, hub);
  }
  return [...hubs.values()];
}
