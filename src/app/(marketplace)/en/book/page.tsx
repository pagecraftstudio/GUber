import type { Metadata } from 'next';
import { UiRoot } from '@/ui/UiRoot';

/** "/en/book" - the booking app (search, book, sign in). Not for search results: the indexable pages are the landing, routes and university hubs. */
export const metadata: Metadata = { title: { absolute: 'Book a trip · MASAR' }, robots: { index: false, follow: true }, alternates: { canonical: '/en/book' } };
export default function BookPage() { return <UiRoot locale="en" />; }
