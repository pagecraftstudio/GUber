'use server';
import { revalidatePath } from 'next/cache';
import { z } from 'zod';
import { requireTenant } from '@/lib/auth/guards';
import { createClient } from '@/lib/supabase/server';

const input = z.object({ id: z.uuid(), status: z.enum(['confirmed', 'rejected', 'delivered', 'cancelled']) });

/** Confirm, reject, deliver or cancel. The database checks the permission and the allowed step; nothing here decides authorization. */
export async function setShipmentStatusAction(raw: unknown): Promise<{ ok: boolean }> {
  const p = input.safeParse(raw);
  if (!p.success) return { ok: false };
  await requireTenant('bookings.write');
  const { error } = await (await createClient()).rpc('set_bag_shipment_status', { p_id: p.data.id, p_status: p.data.status });
  if (error) return { ok: false };
  revalidatePath('/dashboard/bag-shipments');
  return { ok: true };
}
