import type { Metadata } from 'next';
import { Partners } from '@/features/partners/Partners';
import { partnersMetadata } from '@/features/partners/metadata';

/** "/en/partners" - for bus companies, in English. Arabic is "/partners". */
export const dynamic = 'force-dynamic'; // the contact email and phone come from the environment
export const generateMetadata = (): Metadata => partnersMetadata('en');
export default function PartnersEnPage() { return <Partners locale="en" />; }
