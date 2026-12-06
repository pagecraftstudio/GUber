'use client';

import { useCallback, useEffect, useState } from 'react';
import { useDashLang } from '@/features/dashboard/lang';
import { getSupabaseBrowser } from '@/ui/lib/real/supabaseBrowser';

const TEXT = {
  en: {
    title: 'Sign in with Google',
    body: 'Let this account sign in with Google as well as its password. Only the Google account that uses this same email address will be accepted.',
    on: 'Google sign-in is on', off: 'Google sign-in is off', turnOn: 'Turn on', turnOff: 'Turn off',
    saveFailed: 'Could not save. Please try again.', loadFailed: 'Could not load this setting. Please reload the page.',
  },
  ar: {
    title: 'الدخول بحساب Google',
    body: 'اسمح للحساب ده يدخل بجوجل جنب الباسورد. بيتقبل بس حساب جوجل اللي بنفس الإيميل ده.',
    on: 'الدخول بجوجل شغّال', off: 'الدخول بجوجل مقفول', turnOn: 'شغّله', turnOff: 'اقفله',
    saveFailed: 'ماتحفظش. جرّب تاني.', loadFailed: 'مقدرناش نحمّل الإعداد ده. حدّث الصفحة.',
  },
} as const;

/** The signed-in account's own Google sign-in choice. Reads and writes go through RLS and set_my_google_sign_in (0099), which derive the user from the session. */
export function GoogleSignInSwitch({ lang }: { lang?: 'en' | 'ar' }) {
  const dash = useDashLang();
  const x = TEXT[lang ?? dash];
  const [enabled, setEnabled] = useState<boolean | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    getSupabaseBrowser().from('staff_sign_in_methods').select('google_enabled').maybeSingle()
      .then(({ data, error: e }) => { if (e) setError(x.loadFailed); else setEnabled(data?.google_enabled === true); });
  }, [x.loadFailed]);

  const toggle = useCallback(async () => {
    if (enabled === null) return;
    setBusy(true); setError(null);
    const { error: e } = await getSupabaseBrowser().rpc('set_my_google_sign_in', { p_enabled: !enabled });
    if (e) setError(x.saveFailed); else setEnabled(!enabled);
    setBusy(false);
  }, [enabled, x.saveFailed]);

  return (
    <section aria-labelledby="google-h" className="max-w-3xl rounded-2xl border border-line-default bg-surface-card p-5">
      <h2 id="google-h" className="font-bold">{x.title}</h2>
      <p className="mt-1 text-sm text-ink-secondary">{x.body}</p>
      <div className="mt-4 flex items-center justify-between gap-4">
        <p role="status" className="text-sm font-medium">{enabled === null ? '…' : enabled ? x.on : x.off}</p>
        <button type="button" onClick={toggle} disabled={busy || enabled === null} className="rounded-xl border border-line-strong px-4 py-2 text-sm font-medium disabled:opacity-50">
          {enabled ? x.turnOff : x.turnOn}
        </button>
      </div>
      {error ? <p role="alert" className="mt-3 text-sm text-status-danger-fg">{error}</p> : null}
    </section>
  );
}
