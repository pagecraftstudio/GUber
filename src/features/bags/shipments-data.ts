import { requireTenant } from '@/lib/auth/guards';
import { createClient } from '@/lib/supabase/server';
import { createTenantServiceContext } from '@/lib/service/context';

const SELECT = 'id,reference,bags_count,total_amount,currency,status,sender_name,sender_phone,receiver_name,receiver_phone,created_at,'
  + 'trip:trips(departure_at,route:routes(name)),pickup:route_stops!bag_shipments_pickup_fk(name),dropoff:route_stops!bag_shipments_dropoff_fk(name)';

export interface ShipmentRow {
  id: string; reference: string; bagsCount: number; total: number; currency: string; status: string;
  senderName: string; senderPhone: string; receiverName: string; receiverPhone: string; createdAt: string;
  departureAt: string | null; routeName: string | null; pickup: string | null; dropoff: string | null;
}
type Raw = { id: string; reference: string; bags_count: number; total_amount: number | string; currency: string; status: string; sender_name: string; sender_phone: string; receiver_name: string; receiver_phone: string; created_at: string;
  trip: { departure_at: string; route: { name: string } | null } | null; pickup: { name: string } | null; dropoff: { name: string } | null };

/** The signed-in company's shipments, newest first. RLS (bookings.read) is the real filter; company_id is repeated only to use the index. */
export async function listShipments(): Promise<ShipmentRow[]> {
  const auth = await requireTenant('bookings.read');
  const ctx = createTenantServiceContext(await createClient(), auth);
  const { data, error } = await ctx.db.from('bag_shipments').select(SELECT).eq('company_id', ctx.companyId).order('created_at', { ascending: false }).limit(200);
  if (error) throw new Error('shipments_unavailable');
  return (data as unknown as Raw[]).map((r) => ({
    id: r.id, reference: r.reference, bagsCount: r.bags_count, total: Number(r.total_amount), currency: r.currency, status: r.status,
    senderName: r.sender_name, senderPhone: r.sender_phone, receiverName: r.receiver_name, receiverPhone: r.receiver_phone, createdAt: r.created_at,
    departureAt: r.trip?.departure_at ?? null, routeName: r.trip?.route?.name ?? null, pickup: r.pickup?.name ?? null, dropoff: r.dropoff?.name ?? null,
  }));
}

