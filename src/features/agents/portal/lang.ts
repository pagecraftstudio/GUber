import type { Lang } from '@/ds/format';

/** Agent portal language: English unless the person chose Arabic. Anything unrecognised is English (the portal's existing default). */
export const AGENT_LANG_COOKIE = 'malaky-agent-language';
export const parseAgentLang = (raw: string | null | undefined): Lang => (raw === 'ar' ? 'ar' : 'en');
