import type { Lang } from '@/features/dashboard/messages';

/** Time of day in the viewer's language, digits kept Latin so times stay readable next to Arabic text. */
export const timeOf = (lang: Lang) => (iso: string | null | undefined): string =>
  iso ? new Date(iso).toLocaleTimeString(lang === 'ar' ? 'ar-EG-u-nu-latn' : 'en-GB', { hour: '2-digit', minute: '2-digit' }) : '';

/** Which answers are good news (green) and which need the person to do something (amber). */
export const OUTCOME_TONE: Record<string, 'success' | 'warning'> = {
  confirmed: 'success', rejected: 'success', cancelled: 'success', walk_in_added: 'success',
  already_processed: 'warning', no_capacity: 'warning', too_late: 'warning', run_closed: 'warning', walk_in_no_capacity: 'warning',
};
