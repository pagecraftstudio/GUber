import 'server-only';
import { cookies } from 'next/headers';
import type { Lang } from '@/ds/format';
import { AGENT_LANG_COOKIE, parseAgentLang } from './lang';

export async function readAgentLang(): Promise<Lang> {
  return parseAgentLang((await cookies()).get(AGENT_LANG_COOKIE)?.value);
}
