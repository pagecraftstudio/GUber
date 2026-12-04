import Link from 'next/link';
import { InlineAlert } from '@/ds/feedback/InlineAlert';
import { buttonClass } from '@/ds/primitives/button-class';
import { SD } from './textDay';

/** Days before the viewed one that are still open (someone forgot to close them). Without this they are invisible: the pages show one date. */
export function EarlierOpenDays({ lang, basePath, serviceId, dates }: { lang: 'en' | 'ar'; basePath: string; serviceId: string; dates: string[] }) {
  if (dates.length === 0) return null;
  const t = SD[lang];
  return (
    <InlineAlert tone="warning" title={t.earlierTitle}>
      <p>{t.earlierText}</p>
      <ul className="mt-2 flex flex-wrap gap-2">
        {dates.map((d) => <li key={d}><Link href={`${basePath}?service=${serviceId}&date=${d}`} className={buttonClass('secondary', 'md', false)}><span dir="ltr">{d}</span></Link></li>)}
      </ul>
    </InlineAlert>
  );
}
