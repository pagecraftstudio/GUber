import { describe, expect, it } from 'vitest';
import { payrollMonth, toPayRules, toPayrollRun } from './payroll';

const line = (o: object) => ({ run_id: 'r', status: 'draft', period_month: '2026-12-01', currency: 'EGP', paid_on: null, line_id: 'l', driver_id: 'd', driver_name: 'Ali', salary: '3000', trips_count: 3, trip_rate: '50', bonus: 0, advance: 0, deduction: 0, shuttle_difference: '-20', note: null, net: '3150.10', ...o });
describe('payroll', () => {
  it('empty result means no run', () => { expect(toPayrollRun([])).toBeNull(); });
  it('totals the lines in cents', () => {
    const r = toPayrollRun([line({}), line({ line_id: 'm', net: '0.20' })])!;
    expect(r.total).toBe(3150.3); expect(r.lines[0]!.shuttleDifference).toBe(-20); expect(r.status).toBe('draft');
  });
  it('rejects a bad status', () => { expect(() => toPayrollRun([line({ status: 'x' })])).toThrow(); });
  it('pay rules allow drivers without a rule', () => { expect(toPayRules([{ driver_id: 'a', driver_name: 'A', driver_status: 'inactive', monthly_salary: null, per_trip_rate: null, effective_from: null }])[0]).toMatchObject({ active: false, salary: null }); });
  it('month param', () => { expect(payrollMonth('2026-11', '2026-12-24')).toBe('2026-11-01'); expect(payrollMonth('2026-13', '2026-12-24')).toBe('2026-12-01'); expect(payrollMonth(undefined, '2026-12-24')).toBe('2026-12-01'); });
});
