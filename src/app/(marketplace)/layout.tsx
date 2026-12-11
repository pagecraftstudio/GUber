import type { Metadata } from 'next';
import { AnalyticsRoot } from '@/components/analytics/AnalyticsRoot';
import { homeJsonLd, homeMetadata, jsonLdScript } from '@/lib/seo/home';

// Public customer marketplace. This is the only indexable surface; dashboard/admin/driver/operator-login stay noindex (root layout).
export const metadata: Metadata = homeMetadata(process.env);

export default function MarketplaceLayout({ children }: { children: React.ReactNode }) {
  return (
    <>
      <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: jsonLdScript(homeJsonLd(process.env)) }} />
      {children}
      {/* Consent banner + page views (P10). Records nothing until the visitor agrees. */}
      <AnalyticsRoot />
    </>
  );
}
