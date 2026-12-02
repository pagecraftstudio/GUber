'use client';
import { useDashLang } from '@/features/dashboard/lang';
import { MoveBookingForm, type MoveTarget } from '@/features/shuttle-assign/ui/MoveBookingForm';
import { CancelBookingForm, DecideForms } from './BoardForms';
import { timeOf } from './boardFormat';
import { SB } from './textBoard';
import type { BoardBooking } from './types';

function Who({ b, showPhone }: { b: BoardBooking; showPhone: boolean }) {
  const t = SB[useDashLang()];
  return (
    <div>
      <p className="font-medium">{b.customerName ?? (b.source === 'walk_in' ? t.walkInTag : t.staffTag)}</p>
      {b.customerName && b.source !== 'request' && <p className="text-[13px] text-ink-muted">{b.source === 'walk_in' ? t.walkInTag : t.staffTag}</p>}
      {b.customerName && (showPhone ? (b.customerPhone ? <p dir="ltr" className="text-[13px] text-ink-secondary">{b.customerPhone}</p> : null) : <p className="text-[13px] text-ink-muted">{t.phoneHidden}</p>)}
    </div>
  );
}

/** The open requests of one run, oldest first. The preview is a hint; the real check runs again inside the database when Confirm is pressed. */
export function RequestRows({ items, canConfirm, showPhone }: { items: BoardBooking[]; canConfirm: boolean; showPhone: boolean }) {
  const lang = useDashLang();
  const t = SB[lang];
  const time = timeOf(lang);
  return (
    <ul className="space-y-3">
      {items.map((b) => (
        <li key={b.id} className="space-y-2 rounded-xl border border-line-default p-3">
          <div className="flex flex-wrap items-start justify-between gap-3">
            <Who b={b} showPhone={showPhone} />
            <p className="text-sm"><span className="font-medium">{t.trip}:</span> {b.fromName} → {b.toName} · <span dir="ltr">{b.seats}</span> {t.seatsCol}</p>
            <p className="text-[13px] text-ink-muted">{t.requestedAt} <span dir="ltr">{time(b.requestedAt)}</span>{b.expiresAt ? <> · {t.expiresAt} <span dir="ltr">{time(b.expiresAt)}</span></> : null}</p>
          </div>
          <p className={`text-sm ${b.fits && b.canBoard ? 'text-ink-secondary' : 'font-medium'}`} title={t.previewHint}>
            {!b.canBoard ? t.passed : b.fits ? t.fits(b.freeOnSpan) : t.noFit(b.freeOnSpan)}
          </p>
          {canConfirm && <DecideForms bookingId={b.id} canBoard={b.canBoard} />}
        </li>
      ))}
    </ul>
  );
}

/** Confirmed and on-board bookings, or the closed ones: a table with who decided and, for confirmed ones, the cancel action. */
export function BookingTable({ items, canConfirm, showPhone, allowCancel, moveTargets }: { items: BoardBooking[]; canConfirm: boolean; showPhone: boolean; allowCancel: boolean; moveTargets?: MoveTarget[] }) {
  const lang = useDashLang();
  const t = SB[lang];
  const time = timeOf(lang);
  return (
    <div className="overflow-x-auto">
      <table className="w-full text-sm">
        <thead><tr>{[t.passenger, t.trip, t.seatsCol, t.status, t.ticketsCol, ...(allowCancel && canConfirm ? [t.actions] : [])].map((h) => <th key={h} scope="col" className="p-2 text-start font-medium">{h}</th>)}</tr></thead>
        <tbody>
          {items.map((b) => (
            <tr key={b.id} className="border-t border-line-default align-top">
              <td className="p-2"><Who b={b} showPhone={showPhone} /></td>
              <td className="p-2">{b.fromName} → {b.toName}</td>
              <td className="p-2" dir="ltr">{b.seats}</td>
              <td className="p-2">
                <p>{t.statusLabel[b.status]}</p>
                {b.cancelledByName ? <p className="text-[13px] text-ink-muted">{t.cancelledBy(b.cancelledByName, time(b.cancelledAt))}</p>
                  : b.decidedByName ? <p className="text-[13px] text-ink-muted">{t.decidedBy(b.decidedByName, time(b.decidedAt))}</p> : null}
              </td>
              <td className="p-2" dir="ltr">{b.liveTickets}</td>
              {allowCancel && canConfirm && <td className="p-2">{b.status === 'confirmed' ? <div className="space-y-2"><CancelBookingForm bookingId={b.id} />{moveTargets && moveTargets.length > 0 ? <MoveBookingForm bookingId={b.id} targets={moveTargets} /> : null}</div> : null}</td>}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}
