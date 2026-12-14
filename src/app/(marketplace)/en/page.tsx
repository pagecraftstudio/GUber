import type { Metadata } from 'next';
import { Landing } from '@/features/landing/Landing';
import { homeMetadata } from '@/lib/seo/home';

/** "/en" - the public landing page, in English. Arabic is "/"; the booking app is "/en/book". */
export const metadata: Metadata = homeMetadata(process.env, 'en');
export default function HomeEnPage() { return <Landing locale="en" />; }
