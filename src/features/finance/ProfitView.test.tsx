import { renderToStaticMarkup } from 'react-dom/server';
import { describe, expect, it, vi } from 'vitest';
import { DsLangProvider } from '@/ds/lang';
import { groupProfit, toProfitRows } from './profit';
import { ProfitView } from './ProfitView';

vi.mock('next/navigation', () => ({ usePathname: () => '/dashboard/finance/profit' }));
const data = groupProfit(toProfitRows([{ entity_id: 'a', label: 'Cairo - Galala 2026-12-01 07:00', currency: 'EGP', revenue: 500, expenses: 120, profit: 380 }, { entity_id: null, label: null, currency: 'EGP', revenue: 0, expenses: 30, profit: -30 }]));
const view = (lang: 'en' | 'ar', state: 'ok' | 'failed' | 'plan' = 'ok', d = data) => renderToStaticMarkup(<DsLangProvider value={lang}><ProfitView data={d} from="2026-12-01" to="2026-12-31" by="trip" state={state} /></DsLangProvider>);

describe('ProfitView', () => {
  it('shows rows, unassigned row and the net total', () => { const h = view('en'); expect(h).toContain('350.00 EGP'); expect(h).toContain('Cairo - Galala'); expect(h).toContain('Not assigned'); });
  it('Arabic', () => { const h = view('ar'); expect(h).toContain('صافي الربح'); expect(h).toContain('غير موزّع'); expect(h).not.toContain('Net profit'); });
  it('plan, failed, empty', () => { expect(view('en', 'plan', [])).toContain('not included in your plan'); expect(view('en', 'failed', [])).toContain('could not be loaded'); expect(view('en', 'ok', [])).toContain('Nothing recorded'); });
});
