import 'server-only';
import { unstable_cache } from 'next/cache';
import { createClient } from '@supabase/supabase-js';
import { getEnv } from '@/lib/env';

/** A university place by slug (public reference data), 60 s cache. null = unknown/inactive. A database error THROWS (error page, not a false 404). */
export const getUniversityPlace = unstable_cache(async (slug: string): Promise<{ slug: string; ar: string; en: string } | null> => {
  const env = getEnv();
  const db = createClient(env.NEXT_PUBLIC_SUPABASE_URL, env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data, error } = await db.from('places').select('slug,name_ar,name_en').eq('kind', 'university').eq('slug', slug).eq('is_active', true).maybeSingle();
  if (error) throw new Error(`places lookup failed (${error.code ?? 'unknown'})`);
  return data ? { slug: data.slug as string, ar: data.name_ar as string, en: data.name_en as string } : null;
}, ['university-place'], { revalidate: 60 });
