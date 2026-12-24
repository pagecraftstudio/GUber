import { describe, expect, it } from 'vitest';
import { parseExport, summarize, workbookSheets } from './export';

const rev = { day: '2026-11-02', source: 'booking', amount: '110.10', currency: 'EGP', route_name: 'Cairo - Galala', reference: 'R1' };
const exp = (o: object) => ({ spent_on: '2026-11-03', kind: 'expense', category: 'Fuel', account_code: '5100', amount: '40.05', currency: 'EGP', vendor: null, note: null, bus: null, route: null, driver: null, reason: null, ...o });
const pay = { period_month: '2026-11-01', status: 'paid', paid_on: '2026-12-01', driver: 'Ali', salary: 3000, trips: 3, trip_rate: 50, bonus: 0, advance: 0, deduction: 0, net: 3150, currency: 'EGP' };
const data = parseExport([rev, { ...rev, currency: 'USD', amount: 5 }], [exp({}), exp({ kind: 'reversal', amount: '-10.05' })], [pay], '2026-11-01', '2026-11-30');

describe('finance export', () => {
  it('summary nets reversals, never mixes currencies, keeps account codes', () => {
    const [egp, usd] = summarize(data);
    expect(egp).toMatchObject({ currency: 'EGP', revenue: 110.1, expenses: 30, net: 80.1, payrollNet: 3150 });
    expect(egp!.expensesByCategory[0]).toEqual({ key: 'Fuel', accountCode: '5100', amount: 30 });
    expect(usd).toMatchObject({ currency: 'USD', revenue: 5, expenses: 0 });
  });
  it('workbook has the four sheets with stable headers', () => {
    const s = workbookSheets(data);
    expect(s.map((x) => x.sheet)).toEqual(['Summary', 'Revenue', 'Expenses', 'Payroll']);
    expect(s[2]!.data[0]!.map((c) => (c as { value: unknown }).value)).toEqual(['Date', 'Type', 'Category', 'Account code', 'Amount', 'Currency', 'Paid to', 'Note', 'Bus', 'Route', 'Driver', 'Void reason']);
    expect((s[2]!.data[2]![4] as { value: unknown }).value).toBe(-10.05);
  });
  it('rejects a malformed row', () => { expect(() => parseExport([{ day: 1 }], [], [], 'a', 'b')).toThrow(); });
});
