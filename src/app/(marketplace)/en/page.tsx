import type { Metadata } from 'next';
import { MarketplaceHome } from '@/components/seo/MarketplaceHome';
import { homeMetadata } from '@/lib/seo/home';

/** "/en" - the public customer marketplace, in English. Arabic is "/". */
export const metadata: Metadata = homeMetadata(process.env, 'en');
export default function MarketplaceEnPage() { return <MarketplaceHome locale="en" />; }
