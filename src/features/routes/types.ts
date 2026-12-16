import { toBagSettings, type BagSettings } from '@/features/bags/schema';
export type RouteRow = {
  id: string;
  name: string;
  code: string | null;
  origin_name: string;
  destination_name: string;
  description: string | null;
  is_active: boolean;
  return_route_id: string | null;
  bag_capacity: number;
  max_bags_per_passenger: number;
  bag_only_enabled: boolean;
  bag_only_price: number | string | null;
  created_at: string;
  updated_at: string;
};

export type Route = {
  id: string;
  name: string;
  code: string | null;
  originName: string;
  destinationName: string;
  description: string | null;
  isActive: boolean;
  /** The route used for the way back. Every route has one (migration 0033); the link is mutual. */
  returnRouteId: string | null;
  /** Defaults copied into each new trip of this route. */
  bags: BagSettings;
  createdAt: string;
  updatedAt: string;
};

export const ROUTE_SELECT = 'id,name,code,origin_name,destination_name,description,is_active,return_route_id,bag_capacity,max_bags_per_passenger,bag_only_enabled,bag_only_price,created_at,updated_at';

export const toRoute = (r: RouteRow): Route => ({
  id: r.id,
  name: r.name,
  code: r.code,
  originName: r.origin_name,
  destinationName: r.destination_name,
  description: r.description,
  isActive: r.is_active,
  returnRouteId: r.return_route_id,
  bags: toBagSettings(r),
  createdAt: r.created_at,
  updatedAt: r.updated_at,
});
