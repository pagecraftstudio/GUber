import { formatNumber } from '@/ds/format';

/** Arabic copy shows Arabic-Indic digits (D6). Numbers are formatted here; a value a caller already formatted passes through. */
export const an = (v: number | string | undefined): string => (typeof v === 'number' ? formatNumber(v, 'ar') : (v ?? ''));
