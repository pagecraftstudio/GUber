'use client';

import { useState } from 'react';
import { getSupabaseBrowser } from '@/ui/lib/real/supabaseBrowser';
import { buttonClass } from '@/ds/primitives/button-class';

/**
 * Operator login with Google, for accounts that switched it on. The button is only a door: /auth/confirm decides on the server
 * (active company member + own flag) and sends everyone else back here with an error. The PKCE cookie lives on this host, which is the platform host.
 */
export function OperatorGoogleButton() {
  const [failed, setFailed] = useState(false);
  const go = async () => {
    setFailed(false);
    const { error } = await getSupabaseBrowser().auth.signInWithOAuth({
      provider: 'google',
      options: { redirectTo: `${window.location.origin}/auth/confirm?from=operator`, queryParams: { prompt: 'select_account' } },
    });
    if (error) setFailed(true);
  };
  return (
    <div className="space-y-2">
      <button type="button" onClick={go} className={buttonClass('secondary', 'lg', true)}>Continue with Google</button>
      {failed ? <p role="alert" className="text-center text-sm text-status-danger-fg">Google sign-in failed. Please try again.</p> : null}
    </div>
  );
}
