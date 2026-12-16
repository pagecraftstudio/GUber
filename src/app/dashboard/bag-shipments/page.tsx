import { requireTenant } from '@/lib/auth/guards';
import { listShipments } from '@/features/bags/shipments-data';
import { ShipmentsView } from '@/features/bags/ShipmentsView';

export default async function BagShipmentsPage() {
  const auth = await requireTenant('bookings.read');
  const canWrite = auth.membership.permissions.includes('bookings.write');
  return <ShipmentsView rows={await listShipments()} canWrite={canWrite} />;
}
