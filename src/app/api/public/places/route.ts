import type { NextRequest } from 'next/server';
import { invalidRequest, publicRpc, STOPS_CACHE } from '@/lib/public-search/handler';
import { placeSuggestionSchema, placeSuggestQuerySchema, queryObject } from '@/lib/public-search/schema';

/** GET /api/public/places?q= : place suggestions (text match, typo tolerant, plus nearby cities) from the public places list. Same anonymous model as /api/public/trips. */
export const dynamic = 'force-dynamic';

export async function GET(request: NextRequest) {
  const obj = queryObject(request.nextUrl.searchParams);
  const parsed = obj ? placeSuggestQuerySchema.safeParse(obj) : null;
  if (!parsed?.success) return invalidRequest();
  return publicRpc('public_search.places', 'public_place_suggest', { p_q: parsed.data.q, p_limit: 8 }, placeSuggestionSchema, STOPS_CACHE);
}
