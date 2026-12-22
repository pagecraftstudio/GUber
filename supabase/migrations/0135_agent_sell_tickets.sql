-- 0135: sales agents, phase 5b. What an agent needs on screen to sell: the trips it may sell, and the tickets of a paid sale.
-- WHAT: agent_sellable_trips(agent) and agent_request_tickets(request). Read-only apart from the ticket token (below).
-- RULES: sellable = scheduled, future trips on routes of an ACTIVE agreement of this agent (agreement_allows_sale), with free seats; the company id is read from the
--   trip, never from input. Tickets: only for a confirmed sale of this agent (permission agent.bookings.read + branch check); same behaviour as the customer's
--   my_ticket_qr: only the token HASH is stored, so showing the tickets issues a FRESH token and the earlier QR of that ticket stops working.
--   NOTE: this differs from the earlier decision "reprint re-shows the same QR"; that needs the token stored encrypted (a separate, reviewed change).
-- ROLLBACK: drop both functions.
set search_path = public, extensions;

create function public.agent_sellable_trips(p_agent uuid) returns table (trip_id uuid, company_name text, route_name text, origin_name text, destination_name text,
  departure_at timestamptz, price numeric, free_seats int, currency text) language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  if not app_private.has_agent_permission(p_agent, 'agent.bookings.create') then raise exception 'agent not found' using errcode = 'P0002'; end if;
  return query select t.id, co.name::text, ro.name::text, ro.origin_name::text, ro.destination_name::text, t.departure_at, t.price, (t.capacity - t.seats_booked)::int, 'EGP'::text
    from public.trips t join public.routes ro on ro.id = t.route_id and ro.company_id = t.company_id join public.companies co on co.id = t.company_id
   where t.status = 'scheduled' and t.departure_at > now() and t.capacity > t.seats_booked
     and app_private.agreement_allows_sale(p_agent, t.company_id, t.route_id)
   order by t.departure_at limit 200;
end $$;

create function public.agent_request_tickets(p_request uuid) returns table (ticket_index smallint, status text, qr_payload text) language plpgsql security definer set search_path = '' as $$
declare r public.agent_booking_requests%rowtype; k record; v_token text;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  select * into r from public.agent_booking_requests where id = p_request;
  if not found or not app_private.has_agent_permission(r.agent_id, 'agent.bookings.read') or not app_private.agent_branch_ok(r.agent_id, r.branch_id) then
    raise exception 'request not found' using errcode = 'P0002'; end if;
  if r.status <> 'confirmed' or not exists (select 1 from public.trips t where t.id = r.trip_id and t.status in ('scheduled','boarding','in_progress')) then
    raise exception 'tickets are not available for this sale' using errcode = '23514'; end if;
  for k in select tk.id, tk.ticket_index, tk.status from public.tickets tk where tk.booking_id = r.booking_id and tk.company_id = r.company_id and tk.status in ('valid','boarded')
            order by tk.ticket_index for update of tk loop
    ticket_index := k.ticket_index; status := k.status; qr_payload := null;
    if k.status = 'valid' then
      v_token := app_private.new_ticket_token();
      update public.tickets set token_hash = app_private.ticket_token_hash(v_token), token_issued_at = now() where id = k.id;
      qr_payload := 'MALAKY:TICKET:' || v_token;
    end if;
    return next;
  end loop;
  perform app_private.write_audit('agent_user', r.company_id, 'agent.tickets_shown', 'agent_booking_request', r.id, '{}'::jsonb);
end $$;

revoke all on function public.agent_sellable_trips(uuid), public.agent_request_tickets(uuid) from public, anon;
grant execute on function public.agent_sellable_trips(uuid), public.agent_request_tickets(uuid) to authenticated;
