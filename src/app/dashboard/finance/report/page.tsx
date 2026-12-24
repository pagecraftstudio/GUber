import { ReportView } from '@/features/finance/ReportView';
import { loadExport } from '@/features/finance/export-data';
import type { RawSearchParams } from '@/features/auth/search-params';
import { requireTenant } from '@/lib/auth/guards';
import { PERMISSIONS } from '@/lib/auth/permission-keys';
import { firstParams } from '@/lib/validation/common';

export const dynamic = 'force-dynamic';

export default async function ReportPage({ searchParams }: { searchParams: RawSearchParams }) {
  await requireTenant(PERMISSIONS.financeExport);
  return <ReportView data={await loadExport(firstParams(await searchParams))} />;
}
