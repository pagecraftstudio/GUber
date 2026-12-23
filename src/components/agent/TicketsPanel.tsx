'use client';
import { useState, useTransition } from 'react';
import { showTicketsAction } from '@/features/agents/portal/actions';
import type { Lang } from '@/ds/format';
import { AGENT_TEXT } from '@/features/agents/portal/text';
import { Button } from '@/ds/primitives/Button';
import { TicketQrImage } from '@/ui/components/public/TicketQrImage';

type T = { index: number; status: string; payload: string | null };

/** Fresh QR codes are issued on click: showing them again replaces the earlier codes. */
export function TicketsPanel({ requestId, lang = 'en' }: { requestId: string; lang?: Lang }) {
  const t = AGENT_TEXT[lang].tickets;
  const [tickets, setTickets] = useState<T[] | null>(null);
  const [failed, setFailed] = useState(false);
  const [pending, start] = useTransition();
  return (
    <div className="space-y-2">
      <Button type="button" variant="secondary" disabled={pending} onClick={() => start(async () => { const r = await showTicketsAction(requestId); if ('error' in r) { setFailed(true); setTickets(null); } else { setFailed(false); setTickets(r.tickets); } })}>
        {tickets ? t.showNew : t.show}
      </Button>
      {failed ? <p className="text-sm text-ink-secondary" role="alert">{t.unavailable}</p> : null}
      {tickets ? <p className="text-sm text-ink-secondary">{t.replaced}</p> : null}
      <ul className="flex flex-wrap gap-3">
        {tickets?.map((k) => (
          <li key={k.index} className="space-y-1 text-sm text-ink-secondary">
            {k.payload ? <TicketQrImage payload={k.payload} label={t.ticket(k.index)} /> : null}
            <p>{t.ticket(k.index)}{k.status === 'boarded' ? t.boarded : ''}</p>
          </li>
        ))}
      </ul>
    </div>
  );
}
