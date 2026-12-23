import { readTenantConfig } from '@/lib/tenant/config';

/** llms.txt for AI crawlers: plain facts about the platform, only what the product does today. Not used by Google Search. */
export const dynamic = 'force-dynamic';

export function llmsText(siteUrl: string): string {
  return `# MASAR (MasarBus Egypt) / مسار باص مصر

> MASAR is an Egyptian booking platform where students and parents find university bus trips from independent transport companies, compare them and book a seat online. MASAR is the booking platform, not the bus operator: each trip is run by the transport company that lists it. Not related to bus services in Saudi Arabia or Oman that use a similar name.

## Pages
- [Home (Arabic)](${siteUrl}/): search and book university bus trips in Egypt
- [Home (English)](${siteUrl}/en): the same in English
- [For transport companies](${siteUrl}/partners): MASAR gives each bus company its own booking website and tools to manage routes, trips and bookings
- [For sales agents](${siteUrl}/agents): travel offices and ticket sellers sell seats on partner companies' trips, with cash or a prepaid wallet, commission and settlement reports
- [Sitemap](${siteUrl}/sitemap.xml): every public page, including one page per route (for example /routes/fayoum-to-cairo)
`;
}

export function GET(): Response {
  return new Response(llmsText(readTenantConfig(process.env).siteUrl), { headers: { 'content-type': 'text/plain; charset=utf-8', 'cache-control': 'public, max-age=3600' } });
}
