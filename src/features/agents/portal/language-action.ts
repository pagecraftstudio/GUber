'use server';
import { cookies } from 'next/headers';
import { revalidatePath } from 'next/cache';
import { AGENT_LANG_COOKIE, parseAgentLang } from './lang';
import { getAgentServiceContext } from './server';

/** Stores the language choice. Active agent members only; the value is whitelisted, never echoed. A preference, not a security setting. */
export async function setAgentLanguageAction(formData: FormData): Promise<void> {
  await getAgentServiceContext();
  const raw = formData.get('lang');
  const lang = parseAgentLang(typeof raw === 'string' ? raw : null);
  (await cookies()).set(AGENT_LANG_COOKIE, lang, { path: '/', maxAge: 60 * 60 * 24 * 365, sameSite: 'lax', secure: process.env.NODE_ENV === 'production' });
  revalidatePath('/agent', 'layout');
}
