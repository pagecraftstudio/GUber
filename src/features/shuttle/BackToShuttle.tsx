import Link from 'next/link';
import { buttonClass } from '@/ds/primitives/button-class';
import { SD } from './textDay';

/** The way back to the shuttle overview from its sub-pages, keeping the selected service. */
export function BackToShuttle({ lang, serviceId }: { lang: 'en' | 'ar'; serviceId?: string | null }) {
  return <Link href={`/dashboard/shuttle${serviceId ? `?service=${serviceId}` : ''}`} className={`${buttonClass('secondary', 'md', false)} self-start`}>{SD[lang].back}</Link>;
}
