import { describe, expect, it } from 'vitest';
import { renderToStaticMarkup } from 'react-dom/server';
import { reportRange, toReportRows } from '@/features/agents/report';
import { ReportView } from './ReportView';

const row = { agent_id: 'a', agent_name: 'Ag', company_id: 'c', company_name: 'Co', sales_count: '2', gross_sales: '300', refunds_total: '100', cash_sales: '300', prepaid_sales: '0', commission_total: '10' };

describe('agent reports', () => {
  it('maps numeric strings and shows the net of refunds in the total', () => {
    const html = renderToStaticMarkup(<ReportView rows={toReportRows([row])} from="2030-01-01" to="2030-01-31" showAgent showCompany />);
    expect(html).toContain('Net of refunds 200.00');
    expect(html).toContain('300.00');
  });
  it('hides columns the viewer should not see and shows empty and failed states', () => {
    expect(renderToStaticMarkup(<ReportView rows={toReportRows([row])} from="a" to="b" showAgent={false} showCompany />)).not.toContain('>Agent<');
    expect(renderToStaticMarkup(<ReportView rows={[]} from="a" to="b" showAgent showCompany />)).toContain('No sales in this period');
    expect(renderToStaticMarkup(<ReportView rows={null} from="a" to="b" showAgent showCompany failed />)).toContain('could not be loaded');
  });
  it('bad dates fall back to the last 30 days', () => {
    const r = reportRange({ from: 'x', to: '2030-02-10' });
    expect(r).toEqual({ from: '2030-01-12', to: '2030-02-10' });
    expect(reportRange({ from: '2030-01-01', to: '2030-01-05' })).toEqual({ from: '2030-01-01', to: '2030-01-05' });
  });
});
