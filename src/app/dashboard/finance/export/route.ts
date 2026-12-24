import writeExcelFile from 'write-excel-file/node';
import { workbookSheets } from '@/features/finance/export';
import { loadExport } from '@/features/finance/export-data';
import { requireTenant } from '@/lib/auth/guards';
import { PERMISSIONS } from '@/lib/auth/permission-keys';

export const dynamic = 'force-dynamic';

export async function GET(req: Request) {
  await requireTenant(PERMISSIONS.financeExport);
  const q = Object.fromEntries(new URL(req.url).searchParams.entries());
  const data = await loadExport(q);
  if (!data) return new Response('Export failed. Check the dates (at most one year) and your plan.', { status: 400 });
  const buf = await writeExcelFile(workbookSheets(data)).toBuffer();
  return new Response(new Uint8Array(buf), { headers: {
    'content-type': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', 'content-disposition': `attachment; filename="finance-${data.from}-to-${data.to}.xlsx"`, 'cache-control': 'private, no-store',
  } });
}
