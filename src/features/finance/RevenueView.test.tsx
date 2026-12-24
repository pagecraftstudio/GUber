import { renderToStaticMarkup } from 'react-dom/server';
import { describe, expect, it } from 'vitest';
import { DsLangProvider } from '@/ds/lang';
import { RevenueView } from './RevenueView';
import { summarizeRevenue } from './revenue';

const data = summarizeRevenue([{ companyId: 'c', day: '2026-12-01', source: 'agent_commission', routeId: null, routeName: null, currency: 'EGP', amount: -10, entries: 1 }, { companyId: 'c', day: '2026-12-01', source: 'booking', routeId: 'r', routeName: 'Cairo - Galala', currency: 'EGP', amount: 110.5, entries: 2 }]);
const view = (lang: 'en' | 'ar', state: 'ok' | 'failed' | 'plan', d = data) => renderToStaticMarkup(<DsLangProvider value={lang}><RevenueView data={d} from="2026-12-01" to="2026-12-31" state={state} /></DsLangProvider>);

describe('RevenueView', () => {
  it('shows the net total, sources, routes and days in English', () => {
    const h = view('en', 'ok');
    expect(h).toContain('100.50 EGP'); expect(h).toContain('Agent commission'); expect(h).toContain('Cairo - Galala'); expect(h).toContain('No route'); expect(h).toContain('2026-12-01');
  });
  it('renders Arabic labels', () => { const h = view('ar', 'ok'); expect(h).toContain('صافي الإيرادات'); expect(h).toContain('عمولة الوكلاء'); expect(h).not.toContain('Net revenue'); });
  it('plan, failed and empty states', () => {
    expect(view('en', 'plan', [])).toContain('not included in your plan');
    expect(view('en', 'plan', [])).not.toContain('type="date"');
    expect(view('en', 'failed', [])).toContain('could not be loaded');
    expect(view('en', 'ok', [])).toContain('No money recorded');
  });
});
