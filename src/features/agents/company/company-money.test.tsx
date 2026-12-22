import { describe, expect, it, vi } from 'vitest';
import { renderToStaticMarkup } from 'react-dom/server';
import { SalesView } from './SalesView';
import { MoneyView } from './MoneyView';

vi.mock('./money-actions', () => ({ agentMoneyAction: vi.fn() }));
vi.mock('next/navigation', () => ({ usePathname: () => '/dashboard/agents/sales' }));
vi.mock('@/ds/lang', () => ({ useDsLang: () => 'en' }));
const sale = { id: 'a', reference: 'R1', status: 'pending_approval', agent: 'Ag', branch: 'Tama', route: 'A-B', departureAt: '2030-01-01T10:00:00Z', customer: 'Sara', seats: 1, total: 100, mode: 'cash', holdExpiresAt: null, reason: null };
const settlement = (status: string) => ({ id: 's', agent: 'Ag', from: '2030-01-01', to: '2030-01-07', status, gross: 100, commission: 5, netDue: 95, reference: null });

describe('company agent screens', () => {
  it('decide controls only for people who can write and only while waiting', () => {
    expect(renderToStaticMarkup(<SalesView sales={[sale]} refunds={[]} canWrite />)).toContain('Approve');
    expect(renderToStaticMarkup(<SalesView sales={[sale]} refunds={[]} canWrite={false} />)).not.toContain('Approve');
    expect(renderToStaticMarkup(<SalesView sales={[{ ...sale, status: 'confirmed' }]} refunds={[]} canWrite />)).not.toContain('Approve');
  });
  it('settlement buttons follow the state; payment shows the exact amount', () => {
    const html = (st: string, w = true) => renderToStaticMarkup(<MoneyView wallets={[]} settlements={[settlement(st)]} agreements={[]} canWrite={w} />);
    expect(html('draft')).toContain('Close');
    expect(html('closed')).toContain('Record payment · 95.00 EGP');
    expect(html('settled')).not.toContain('Record payment');
    expect(html('draft', false)).not.toContain('Close');
  });
});
