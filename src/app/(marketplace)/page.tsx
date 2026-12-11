import type { Metadata } from 'next';
import { MarketplaceHome } from '@/components/seo/MarketplaceHome';
import { homeMetadata } from '@/lib/seo/home';

/** "/" - the public customer marketplace, in Arabic. English is "/en". Trip search is the anon-callable RPC public_search_trips; booking requires a customer sign-in. */
export const metadata: Metadata = homeMetadata(process.env, 'ar');
export default function MarketplacePage() { return <MarketplaceHome locale="ar" />; }
