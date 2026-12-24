import { z } from 'zod';

const num = z.coerce.number();
const rawSchema = z.array(z.object({
  id: z.string(), spent_on: z.string(), category_id: z.string(), category_name: z.string(), amount: num, currency: z.string(), vendor: z.string().nullable(), note: z.string().nullable(),
  bus_id: z.string().nullable(), bus_label: z.string().nullable(), route_id: z.string().nullable(), route_name: z.string().nullable(), driver_id: z.string().nullable(),
  voided: z.boolean(), void_reason: z.string().nullable(), receipts: z.array(z.object({ id: z.string(), path: z.string(), mime: z.string() })),
}));
export type ExpenseRow = { id: string; spentOn: string; categoryName: string; amount: number; currency: string; vendor: string | null; note: string | null; busLabel: string | null; routeName: string | null; voided: boolean; voidReason: string | null; receipts: { id: string; path: string; mime: string; url?: string }[] };
export const toExpenseRows = (raw: unknown): ExpenseRow[] => rawSchema.parse(raw).map((r) => ({
  id: r.id, spentOn: r.spent_on, categoryName: r.category_name, amount: r.amount, currency: r.currency, vendor: r.vendor, note: r.note, busLabel: r.bus_label, routeName: r.route_name,
  voided: r.voided, voidReason: r.void_reason, receipts: r.receipts,
}));

/** Voided expenses are listed but never counted. One total per currency, in integer cents. */
export function expenseTotals(rows: readonly ExpenseRow[]): { currency: string; total: number }[] {
  const m = new Map<string, number>();
  for (const r of rows) if (!r.voided) m.set(r.currency, (m.get(r.currency) ?? 0) + Math.round(r.amount * 100));
  return [...m.entries()].sort(([a], [b]) => a.localeCompare(b)).map(([currency, c]) => ({ currency, total: c / 100 }));
}

export const MAX_RECEIPT_BYTES = 5_242_880; // equal to 0140 bucket file_size_limit
export type ReceiptType = { mime: 'image/png' | 'image/jpeg' | 'image/webp' | 'application/pdf'; ext: 'png' | 'jpg' | 'webp' | 'pdf' };
const at = (b: Uint8Array, sig: number[], from = 0) => sig.every((v, i) => b[from + i] === v);
/** Decides the type from the first bytes; the browser's MIME type and file name are never trusted. */
export function sniffReceipt(b: Uint8Array): ReceiptType | null {
  if (b.length < 12) return null;
  if (at(b, [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) return { mime: 'image/png', ext: 'png' };
  if (at(b, [0xff, 0xd8, 0xff])) return { mime: 'image/jpeg', ext: 'jpg' };
  if (at(b, [0x52, 0x49, 0x46, 0x46]) && at(b, [0x57, 0x45, 0x42, 0x50], 8)) return { mime: 'image/webp', ext: 'webp' };
  if (at(b, [0x25, 0x50, 0x44, 0x46, 0x2d])) return { mime: 'application/pdf', ext: 'pdf' };
  return null;
}
