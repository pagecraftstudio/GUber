import { HomeCoverage } from '@/components/seo/HomeCoverage';
import { HomeIntro } from '@/components/seo/HomeIntro';
import { homeFaqJsonLd } from '@/lib/seo/home-content';
import { jsonLdScript } from '@/lib/seo/home';
import { UiRoot } from '@/ui/UiRoot';

/**
 * "/" - the public customer marketplace. No session needed: trip search is the anon-callable RPC
 * public_search_trips; booking, my bookings and tickets require a customer sign-in (RLS + RPC checks).
 * Real Supabase backend only: a production build refuses mock data (next.config.ts, ui/lib/runtime.ts).
 * The app is client-only, so HomeIntro adds server-rendered text (and matching FAQPage markup) for crawlers.
 */
export default function MarketplacePage() {
  return (
    <>
      <UiRoot />
      <HomeIntro />
      <HomeCoverage />
      <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: jsonLdScript(homeFaqJsonLd()) }} />
    </>
  );
}
