import { renderToStaticMarkup } from 'react-dom/server';
import { describe, expect, it, vi } from 'vitest';
import { DsLangProvider } from '@/ds/lang';
import { CloseView, type CloseProps } from './CloseView';

vi.mock('./close-actions', () => ({ closeAction: vi.fn() }));
vi.mock('next/navigation', () => ({ usePathname: () => '/dashboard/finance/close', useRouter: () => ({ refresh: vi.fn() }) }));
const props = (o: Partial<CloseProps> = {}): CloseProps => ({ rows: [{ kind: 'close', closedThrough: '2026-11-30', reason: null, at: '2026-12-02T10:00:00Z', current: true }], from: '2026-12-01', to: '2026-12-31', maxMonth: '2026-11', state: 'ok', canClose: true, canExport: true, ...o });
const view = (lang: 'en' | 'ar', o: Partial<CloseProps> = {}) => renderToStaticMarkup(<DsLangProvider value={lang}><CloseView {...props(o)} /></DsLangProvider>);

describe('CloseView', () => {
  it('shows the closed-through date, close, reopen and export', () => { const h = view('en'); expect(h).toContain('2026-11-30'); expect(h).toContain('Reopen the latest month'); expect(h).toContain('Download Excel'); expect(h).toContain('/dashboard/finance/report'); });
  it('nothing closed: no reopen', () => { const h = view('en', { rows: [] }); expect(h).toContain('Nothing is closed yet'); expect(h).not.toContain('Reopen the latest month'); });
  it('export-only viewers get no close forms; read-only get no export', () => {
    expect(view('en', { canClose: false })).not.toContain('Reopen the latest month'); expect(view('en', { canClose: false })).toContain('Download Excel');
    expect(view('en', { canClose: false, canExport: false })).not.toContain('Download Excel');
  });
  it('Arabic and plan state', () => { expect(view('ar')).toContain('مقفول لحد'); expect(view('en', { state: 'plan', rows: [] })).toContain('not included in your plan'); });
});
