'use server';
import { revalidatePath } from 'next/cache';
import { z } from 'zod';
import { requireCustomer } from '@/lib/auth/guards';
import { createClient } from '@/lib/supabase/server';

/** Customer cancels their own pending bag request. The database checks ownership and that it is still pending. */
export async function cancelMyBagShipmentAction(raw: unknown): Promise<{ ok: boolean }> {
  const id = z.uuid().safeParse(raw);
  if (!id.success) return { ok: false };
  await requireCustomer();
  const { error } = await (await createClient()).rpc('cancel_my_bag_shipment', { p_id: id.data });
  if (error) return { ok: false };
  revalidatePath('/my-bookings/bags');
  return { ok: true };
}
