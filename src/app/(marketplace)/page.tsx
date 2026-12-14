import type { Metadata } from 'next';
import { Landing } from '@/features/landing/Landing';
import { homeMetadata } from '@/lib/seo/home';

/** "/" - the public landing page, in Arabic. English is "/en"; the booking app is "/book". */
export const metadata: Metadata = homeMetadata(process.env, 'ar');
export default function HomePage() { return <Landing locale="ar" />; }
