import { renderToStaticMarkup } from 'react-dom/server';
import { describe, expect, it, vi } from 'vitest';
import { DsLangProvider } from '@/ds/lang';
import { PayrollView, type PayrollProps } from './PayrollView';
import { toPayRules, toPayrollRun } from './payroll';

vi.mock('./payroll-actions', () => ({ payrollAction: vi.fn() }));
vi.mock('next/navigation', () => ({ usePathname: () => '/dashboard/finance/payroll', useRouter: () => ({ refresh: vi.fn() }) }));
const line = { run_id: 'r', status: 'draft', period_month: '2026-12-01', currency: 'EGP', paid_on: null, line_id: 'l', driver_id: 'd', driver_name: 'Ali', salary: 3000, trips_count: 3, trip_rate: 50, bonus: 0, advance: 0, deduction: 0, shuttle_difference: -20, note: null, net: 3150 };
const rules = toPayRules([{ driver_id: 'd', driver_name: 'Ali', driver_status: 'active', monthly_salary: 3000, per_trip_rate: 50, effective_from: '2026-01-01' }]);
const props = (o: Partial<PayrollProps> = {}): PayrollProps => ({ run: toPayrollRun([line]), rules, month: '2026-12-01', today: '2026-12-24', state: 'ok', canWrite: true, canClose: true, ...o });
const view = (lang: 'en' | 'ar', o: Partial<PayrollProps> = {}) => renderToStaticMarkup(<DsLangProvider value={lang}><PayrollView {...props(o)} /></DsLangProvider>);

describe('PayrollView', () => {
  it('draft shows total, editable lines and approve', () => { const h = view('en'); expect(h).toContain('3,150.00 EGP'); expect(h).toContain('Approve run'); expect(h).toContain('Refresh from trips'); expect(h).toContain('Pay rules'); });
  it('approved run is frozen and offers pay to closers only', () => {
    const run = toPayrollRun([{ ...line, status: 'approved' }]);
    expect(view('en', { run })).toContain('Mark paid'); expect(view('en', { run })).not.toContain('name="bonus"');
    expect(view('en', { run, canClose: false })).not.toContain('Mark paid');
  });
  it('read-only viewers get no buttons or rules', () => { const h = view('en', { canWrite: false, canClose: false }); expect(h).not.toContain('Approve run'); expect(h).not.toContain('Pay rules'); });
  it('no run offers create; Arabic labels; plan state', () => {
    expect(view('en', { run: null })).toContain('Create run'); expect(view('ar')).toContain('إجمالي المطلوب دفعه');
    expect(view('en', { state: 'plan', run: null })).toContain('not included in your plan');
  });
});
