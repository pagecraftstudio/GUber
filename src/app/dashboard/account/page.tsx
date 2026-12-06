import { requireTenant } from '@/lib/auth/guards';
import { Bi } from '@/components/dashboard/T';
import { PageHeader } from '@/components/dashboard/PageHeader';
import { GoogleSignInSwitch } from '@/features/auth/GoogleSignInSwitch';

export default async function AccountPage() {
  await requireTenant(); // any active member; the switch only ever touches the caller's own row
  return (
    <>
      <PageHeader eyebrow="Workspace" title={<Bi en="My account" ar="حسابي" />} description={<Bi en="How you sign in." ar="طريقة دخولك." />} />
      <GoogleSignInSwitch  />
    </>
  );
}
