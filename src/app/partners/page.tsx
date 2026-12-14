import type { Metadata } from 'next';
import { Partners } from '@/features/partners/Partners';
import { partnersMetadata } from '@/features/partners/metadata';

/** "/partners" - for bus companies, in Arabic. English is "/en/partners". */
export const dynamic = 'force-dynamic'; // the contact email and phone come from the environment
export const generateMetadata = (): Metadata => partnersMetadata('ar');
export default function PartnersPage() { return <Partners locale="ar" />; }
