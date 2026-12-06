import Link from 'next/link';
import { redirect } from 'next/navigation';
import { AuthCard } from '@/components/ui/AuthCard';
import { Alert } from '@/components/ui/Alert';
import { Field } from '@/components/ui/Field';
import { SubmitButton } from '@/components/ui/SubmitButton';
import { AuthCaptchaField } from '@/components/captcha/AuthCaptchaField';
import { OperatorGoogleButton } from '@/features/auth/OperatorGoogleButton';
import { loginAction } from '@/features/auth/actions';
import { readFlash, type RawSearchParams } from '@/features/auth/search-params';
import { getAuthContext } from '@/lib/auth/context';
import { landingPathFor } from '@/lib/auth/permissions';
import { safeNextPath } from '@/lib/auth/redirect';
import { CUSTOMER_LOGIN_PATH } from '@/lib/auth/paths';

export const metadata = { title: 'Operator sign in' };

export default async function LoginPage({ searchParams }: { searchParams: RawSearchParams }) {
  const ctx = await getAuthContext();
  const { error, notice, next } = await readFlash(searchParams);
  if (ctx) redirect(safeNextPath(next, landingPathFor(ctx)));

  return (
    <AuthCard title="Operator sign in" subtitle="For transport company staff, drivers and platform administrators.">
      {error ? <Alert kind="error">{error}</Alert> : null}
      {notice ? <Alert kind="info">{notice}</Alert> : null}
      <form action={loginAction} className="space-y-4">
        <input type="hidden" name="next" value={safeNextPath(next, '')} />
        <Field label="Email" name="email" type="email" autoComplete="email" maxLength={254} />
        <Field label="Password" name="password" type="password" autoComplete="current-password" maxLength={72} />
        <AuthCaptchaField action="login" />
        <SubmitButton>Sign in</SubmitButton>
      </form>
      <OperatorGoogleButton />
      <p className="text-center text-sm text-ink-muted">
        <Link href="/forgot-password?from=operator" className="underline underline-offset-2 hover:text-ink-primary">
          Forgot your password?
        </Link>
      </p>
      <p className="text-center text-sm text-ink-muted">
        Booking a trip?{' '}
        <Link href={CUSTOMER_LOGIN_PATH} className="underline underline-offset-2 hover:text-ink-primary">
          Passenger sign in
        </Link>
      </p>
    </AuthCard>
  );
}
