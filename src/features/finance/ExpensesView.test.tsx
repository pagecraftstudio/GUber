import { renderToStaticMarkup } from 'react-dom/server';
import { describe, expect, it, vi } from 'vitest';
import { DsLangProvider } from '@/ds/lang';
import { ExpensesView, type ExpensesProps } from './ExpensesView';
import { toExpenseRows } from './expenses';

vi.mock('./expense-actions', () => ({ expenseAction: vi.fn(), uploadReceiptAction: vi.fn() }));
vi.mock('next/navigation', () => ({ usePathname: () => '/dashboard/finance/expenses', useRouter: () => ({ refresh: vi.fn() }) }));

const rows = toExpenseRows([
  { id: 'a', spent_on: '2026-12-01', category_id: 'c', category_name: 'Fuel', amount: 250.5, currency: 'EGP', vendor: 'Total', note: null, bus_id: null, bus_label: 'ABC 123', route_id: null, route_name: null, driver_id: null, voided: false, void_reason: null, receipts: [{ id: 'r', path: 'p', mime: 'application/pdf' }] },
  { id: 'b', spent_on: '2026-12-02', category_id: 'c', category_name: 'Tolls', amount: 40, currency: 'EGP', vendor: null, note: null, bus_id: null, bus_label: null, route_id: null, route_name: null, driver_id: null, voided: true, void_reason: 'entered twice', receipts: [] },
]);
rows[0]!.receipts[0]!.url = 'https://x/r'; // the page adds signed links after loading
const props: ExpensesProps = { rows, categories: [{ id: 'c', label: 'Fuel', active: true, accountCode: null }], buses: [], routes: [], drivers: [], from: '2026-12-01', to: '2026-12-31', today: '2026-12-24', state: 'ok', canWrite: true };
const view = (lang: 'en' | 'ar', p: Partial<ExpensesProps> = {}) => renderToStaticMarkup(<DsLangProvider value={lang}><ExpensesView {...props} {...p} /></DsLangProvider>);

describe('ExpensesView', () => {
  it('totals ignore voided rows and the void reason is shown', () => { const h = view('en'); expect(h).toContain('250.50 EGP'); expect(h).toContain('entered twice'); expect(h).toContain('Receipt 1'); });
  it('Arabic labels', () => { const h = view('ar'); expect(h).toContain('إجمالي المصروف'); expect(h).not.toContain('Total spent'); });
  it('read-only viewers get no forms', () => { const h = view('en', { canWrite: false }); expect(h).not.toContain('Add expense'); expect(h).not.toContain('type="file"'); });
  it('plan state', () => { expect(view('en', { state: 'plan', rows: [] })).toContain('not included in your plan'); });
});
