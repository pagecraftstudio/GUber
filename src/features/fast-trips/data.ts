import 'server-only';
import { cache } from 'react';
import { createClient } from '@supabase/supabase-js';
import { getEnv } from '@/lib/env';
import { parseFastTrips, type FastTripRow } from './schema';

/**
 * Fast trips through the anonymous RPC public_shuttle_services (0096). Who is eligible (published site, booking on, plan with the shuttle feature,
 * live company) is decided inside it. `companyId` is the one resolve_tenant_by_slug returned for this request: never the URL or content.
 * Marketplace: no id (all companies). A failure THROWS; callers decide (the site and the marketplace show nothing instead of an error).
 */
export const getFastTrips = cache(async (companyId?: string): Promise<FastTripRow[]> => {
  const env = getEnv();
  const client = createClient(env.NEXT_PUBLIC_SUPABASE_URL, env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data, error } = await client.rpc('public_shuttle_services', { p_company_id: companyId ?? null, p_limit: 50 });
  if (error) throw new Error(`public_shuttle_services failed (${error.code ?? 'unknown'})`);
  const rows = parseFastTrips(data);
  return companyId ? rows.filter((r) => r.company_id === companyId) : rows;   // defence in depth: a company site never renders another company's row
});
