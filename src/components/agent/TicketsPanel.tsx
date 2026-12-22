'use client';
import { useState, useTransition } from 'react';
import { showTicketsAction } from '@/features/agents/portal/actions';
import { Button } from '@/ds/primitives/Button';
import { TicketQrImage } from '@/ui/components/public/TicketQrImage';

type T = { index: number; status: string; payload: string | null };

/** Fresh QR codes are issued on click: showing them again replaces the earlier codes. */
export function TicketsPanel({ requestId }: { requestId: string }) {
  const [tickets, setTickets] = useState<T[] | null>(null);
  const [failed, setFailed] = useState(false);
  const [pending, start] = useTransition();
  return (
    <div className="space-y-2">
      <Button type="button" variant="secondary" disabled={pending} onClick={() => start(async () => { const r = await showTicketsAction(requestId); if ('error' in r) { setFailed(true); setTickets(null); } else { setFailed(false); setTickets(r.tickets); } })}>
        {tickets ? 'Show new tickets' : 'Show tickets'}
      </Button>
      {failed ? <p className="text-sm text-ink-secondary" role="alert">Tickets are not available for this sale.</p> : null}
      {tickets ? <p className="text-sm text-ink-secondary">Showing tickets again makes the earlier QR codes stop working.</p> : null}
      <ul className="flex flex-wrap gap-3">
        {tickets?.map((t) => (
          <li key={t.index} className="space-y-1 text-sm text-ink-secondary">
            {t.payload ? <TicketQrImage payload={t.payload} label={`Ticket ${t.index}`} /> : null}
            <p>Ticket {t.index}{t.status === 'boarded' ? ' · boarded' : ''}</p>
          </li>
        ))}
      </ul>
    </div>
  );
}
