'use client';
import { MemberShell } from '@/features/my-subscriptions/ui/MemberShell';
import type { Availability, MyShuttleBooking, ShuttleProfile } from '../types';
import { MyShuttleView } from './MyShuttleView';
import { ShuttleRequestView } from './ShuttleRequestView';
import { CT } from './text';

/** Client wrappers: a server page can only pass serialisable props, so the language-aware render function lives here (same shell as the subscription screens). */
export const ShuttleRequestScreen = (p: { availability: Availability; profile: ShuttleProfile }) => (
  <MemberShell backHref="/my-bookings/shuttle">{(lang) => (<><h1 className="mb-4 text-xl font-bold">{CT[lang].title}</h1><ShuttleRequestView lang={lang} {...p} /></>)}</MemberShell>
);
export const MyShuttleScreen = (p: { bookings: MyShuttleBooking[]; serviceHref: string | null }) => (
  <MemberShell>{(lang) => <MyShuttleView lang={lang} {...p} />}</MemberShell>
);
