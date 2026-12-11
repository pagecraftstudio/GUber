import { HomeCoverage } from '@/components/seo/HomeCoverage';
import { HomeIntro } from '@/components/seo/HomeIntro';
import { homeFaqJsonLd } from '@/lib/seo/home-content';
import { homeJsonLd, jsonLdScript, type HomeLocale } from '@/lib/seo/home';
import { UiRoot } from '@/ui/UiRoot';

/**
 * The public marketplace home. "/" is Arabic and "/en" is English. The app is client-only, so HomeIntro and HomeCoverage add
 * server-rendered text (and matching JSON-LD) for crawlers; the language shown first follows the URL.
 */
export function MarketplaceHome({ locale }: { locale: HomeLocale }) {
  return (
    <>
      <UiRoot locale={locale} />
      <HomeIntro first={locale} />
      <HomeCoverage first={locale} />
      <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: jsonLdScript(homeJsonLd(process.env, locale)) }} />
      <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: jsonLdScript(homeFaqJsonLd()) }} />
    </>
  );
}
