import 'server-only';
import { z } from 'zod';
import type { SupabaseClient } from '@supabase/supabase-js';
import type { Place } from './types';

const rowSchema = z.object({ id: z.string().uuid(), kind: z.enum(['governorate', 'city']), parent_id: z.string().uuid(), slug: z.string(), name_ar: z.string(), name_en: z.string() });

/** Governorates and cities of the places list (global reference data, readable by any signed-in user). Empty on error: the form still takes free text. */
export async function loadPlaces(db: SupabaseClient): Promise<Place[]> {
  const { data, error } = await db.from('places').select('id,kind,parent_id,slug,name_ar,name_en').in('kind', ['governorate', 'city']).eq('is_active', true).order('sort_order').limit(500);
  if (error || !data) return [];
  return z.array(rowSchema).parse(data).map((r) => ({ id: r.id, kind: r.kind, parentId: r.parent_id, slug: r.slug, nameAr: r.name_ar, nameEn: r.name_en }));
}

export type Country = { code: string; nameEn: string };

/** Countries of the places list, for the platform admin company form. Empty on error: the form falls back to a 2-letter text field. */
export async function loadCountries(db: SupabaseClient): Promise<Country[]> {
  const { data, error } = await db.from('places').select('country,name_en').eq('kind', 'country').eq('is_active', true).order('name_en').limit(250);
  if (error || !data) return [];
  return z.array(z.object({ country: z.string().length(2), name_en: z.string() })).parse(data).map((r) => ({ code: r.country, nameEn: r.name_en }));
}
