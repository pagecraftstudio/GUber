import type { Metadata } from 'next';
import { UiRoot } from '@/ui/UiRoot';

/** "/book" - the booking app (search, book, sign in). Not for search results: the indexable pages are the landing, routes and university hubs. */
export const metadata: Metadata = { title: { absolute: 'احجز رحلتك · مسار' }, robots: { index: false, follow: true }, alternates: { canonical: '/book' } };
export default function BookPage() { return <UiRoot locale="ar" />; }
