import type { Metadata } from 'next';
import { AnalyticsRoot } from '@/components/analytics/AnalyticsRoot';
import { RatingPopup } from '@/features/ratings/ui/RatingPopup';
import { readTenantConfig } from '@/lib/tenant/config';

// Public customer marketplace. This is the only indexable surface; dashboard/admin/driver/operator-login stay noindex (root layout).
// Title, canonical and hreflang are set per page (home "/" and "/en"); the other pages here only share the origin and indexability.
export const metadata: Metadata = {
  metadataBase: new URL(readTenantConfig(process.env).siteUrl),
  robots: { index: true, follow: true },
};

export default function MarketplaceLayout({ children }: { children: React.ReactNode }) {
  return (
    <>
      {children}
      {/* Consent banner + page views (P10). Records nothing until the visitor agrees. */}
      <AnalyticsRoot />
      <RatingPopup />
    </>
  );
}
