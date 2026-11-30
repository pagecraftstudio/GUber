import { mapDbError } from '@/lib/db/map-error';
import type { TenantServiceContext } from '@/lib/service/context';
import type { ArriveInput, SessionAction, WalkInInput } from '@/features/shuttle/schema';
import { toActionResult, toWalkInResult } from '@/features/shuttle/types';
import type { ActionResult, WalkInResult } from '@/features/shuttle/types';
import type { AlightInput, BoardTicketInput, BoardWalkInInput, CloseAboardInput, IdentityInput, VoidBoardingInput } from './schema';
import {
  toAlightAnswer, toBoardAnswer, toCloseAboardAnswer, toDriverSessions, toIdentityCard, toManifest, toVoidAnswer,
  type AlightAnswer, type BoardAnswer, type CloseAboardAnswer, type DriverSession, type IdentityCard, type Manifest, type VoidAnswer,
} from './types';

export type ShuttleDriverRepository = {
  mySessions(ctx: TenantServiceContext): Promise<DriverSession[]>;
  manifest(ctx: TenantServiceContext, sessionId: string): Promise<Manifest>;
  openLoading(ctx: TenantServiceContext, i: SessionAction): Promise<ActionResult>;
  closeLoading(ctx: TenantServiceContext, i: SessionAction): Promise<ActionResult>;
  depart(ctx: TenantServiceContext, i: SessionAction): Promise<ActionResult>;
  arrive(ctx: TenantServiceContext, i: ArriveInput): Promise<ActionResult>;
  boardTicket(ctx: TenantServiceContext, i: BoardTicketInput): Promise<BoardAnswer>;
  boardWalkIn(ctx: TenantServiceContext, i: BoardWalkInInput): Promise<BoardAnswer>;
  addWalkIn(ctx: TenantServiceContext, i: WalkInInput): Promise<WalkInResult>;
  alight(ctx: TenantServiceContext, i: AlightInput): Promise<AlightAnswer>;
  closeAboard(ctx: TenantServiceContext, i: CloseAboardInput): Promise<CloseAboardAnswer>;
  voidBoarding(ctx: TenantServiceContext, i: VoidBoardingInput): Promise<VoidAnswer>;
  identity(ctx: TenantServiceContext, i: IdentityInput): Promise<IdentityCard>;
};

/** Every call is an RPC: the company comes from the session / boarding row inside the database, which checks the permission and the driver binding again. */
async function rpc<T>(ctx: TenantServiceContext, fn: string, args: Record<string, unknown> | undefined, map: (raw: unknown) => T): Promise<T> {
  const { data, error } = await ctx.db.rpc(fn, args as never);
  if (error) throw mapDbError(error);
  return map(data);
}

const base = (i: SessionAction) => ({ p_session: i.sessionId, p_expected_state: i.expectedState, p_key: i.key });

export const shuttleDriverRepository: ShuttleDriverRepository = {
  mySessions: (ctx) => rpc(ctx, 'shuttle_my_driver_sessions', undefined, toDriverSessions),
  manifest: (ctx, sessionId) => rpc(ctx, 'shuttle_driver_manifest', { p_session: sessionId }, toManifest),
  openLoading: (ctx, i) => rpc(ctx, 'shuttle_open_loading', base(i), toActionResult),
  closeLoading: (ctx, i) => rpc(ctx, 'shuttle_close_loading', base(i), toActionResult),
  depart: (ctx, i) => rpc(ctx, 'shuttle_depart', base(i), toActionResult),
  arrive: (ctx, i) => rpc(ctx, 'shuttle_arrive', { ...base(i), p_occurred_at: i.occurredAt ?? null, p_reason: i.reason ?? null }, toActionResult),
  boardTicket: (ctx, i) => rpc(ctx, 'shuttle_board_ticket', { p_session: i.sessionId, p_code: i.code, p_key: i.key }, toBoardAnswer),
  boardWalkIn: (ctx, i) => rpc(ctx, 'shuttle_board_walk_in', { p_session: i.sessionId, p_booking: i.bookingId, p_key: i.key }, toBoardAnswer),
  addWalkIn: (ctx, i) => rpc(ctx, 'shuttle_add_walk_in', { p_session: i.sessionId, p_to_pos: i.toPos, p_seats: i.seats, p_key: i.key }, toWalkInResult),
  alight: (ctx, i) => rpc(ctx, 'shuttle_alight', { p_session: i.sessionId, p_boarding_ids: i.boardingIds ?? null, p_key: i.key }, toAlightAnswer),
  closeAboard: (ctx, i) => rpc(ctx, 'shuttle_close_aboard', { p_session: i.sessionId, p_reason: i.reason, p_key: i.key }, toCloseAboardAnswer),
  voidBoarding: (ctx, i) => rpc(ctx, 'shuttle_void_boarding', { p_boarding: i.boardingId, p_reason: i.reason, p_key: i.key }, toVoidAnswer),
  identity: (ctx, i) => rpc(ctx, 'shuttle_scan_identity', { p_session: i.sessionId, p_code: i.code }, toIdentityCard),
};
