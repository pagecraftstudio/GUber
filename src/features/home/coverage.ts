import 'server-only';
import { unstable_cache } from 'next/cache';
import { createClient } from '@supabase/supabase-js';
import { z } from 'zod';
import { getEnv } from '@/lib/env';

/**
 * One row of public_marketplace_coverage (0103): company + route that has a bookable trip now. Allow-list: zod strips any column added later
 * until it is listed here on purpose. No ids, no trips, no times.
 */
export const coverageRowSchema = z.object({
  company_name: z.string(), company_slug: z.string().regex(/^[a-z0-9](-?[a-z0-9])*$/),
  origin_name: z.string(), destination_name: z.string(),
  lowest_price: z.union([z.number(), z.string().regex(/^\d+(\.\d+)?$/)]), currency: z.string().length(3),
});
export type CoverageRow = z.infer<typeof coverageRowSchema>;

/** A malformed row is dropped, never fatal. */
export const parseCoverage = (data: unknown): CoverageRow[] =>
  (Array.isArray(data) ? data : []).flatMap((r) => { const p = coverageRowSchema.safeParse(r); return p.success ? [p.data] : []; });

/** Cached 30 s (same freshness as the public trips API). A failure yields no rows: the home page just omits the list, it never errors. */
export const getCoverage = unstable_cache(async (): Promise<CoverageRow[]> => {
  try {
    const env = getEnv();
    const client = createClient(env.NEXT_PUBLIC_SUPABASE_URL, env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY, { auth: { persistSession: false, autoRefreshToken: false } });
    const { data, error } = await client.rpc('public_marketplace_coverage', { p_limit: 50 });
    return error ? [] : parseCoverage(data);
  } catch { return []; }
}, ['home-coverage'], { revalidate: 30 });
