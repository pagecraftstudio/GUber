import { describe, expect, it } from 'vitest';
import { expenseTotals, sniffReceipt, toExpenseRows } from './expenses';

const row = (o: object) => ({ id: 'a', spent_on: '2026-12-01', category_id: 'c', category_name: 'Fuel', amount: '10.10', currency: 'EGP', vendor: null, note: null, bus_id: null, bus_label: null, route_id: null, route_name: null, driver_id: null, voided: false, void_reason: null, receipts: [], ...o });

describe('expenses', () => {
  it('totals skip voided rows and never mix currencies', () => {
    const rows = toExpenseRows([row({}), row({ amount: '0.20' }), row({ voided: true, amount: '99' }), row({ currency: 'USD', amount: '5' })]);
    expect(expenseTotals(rows)).toEqual([{ currency: 'EGP', total: 10.3 }, { currency: 'USD', total: 5 }]);
  });
  it('rejects a malformed row', () => { expect(() => toExpenseRows([{ id: 1 }])).toThrow(); });
  it('sniffs by bytes, not by claim', () => {
    const pad = (a: number[]) => new Uint8Array([...a, ...new Array(16).fill(0)]);
    expect(sniffReceipt(pad([0x25, 0x50, 0x44, 0x46, 0x2d]))?.ext).toBe('pdf');
    expect(sniffReceipt(pad([0xff, 0xd8, 0xff]))?.ext).toBe('jpg');
    expect(sniffReceipt(new TextEncoder().encode('<svg xmlns="http://www.w3.org/2000/svg"></svg>'))).toBeNull();
    expect(sniffReceipt(new Uint8Array(4))).toBeNull();
  });
});
