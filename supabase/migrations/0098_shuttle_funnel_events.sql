-- 0098 S9b: shuttle request funnel events (data only, no schema change). Marketplace surface, no properties: nothing about the rider, the run or the stations.
--   shuttle_view           the request form was shown with at least one bus taking requests
--   shuttle_request_submit the rider pressed send
--   shuttle_request_sent   the request was accepted (it holds no seat until staff confirm)
-- ROLLBACK: delete from public.analytics_event_catalog where event in ('shuttle_view', 'shuttle_request_submit', 'shuttle_request_sent');
-- Runner note: needs 0068. Apply BEFORE deploying the client code that sends them (unknown events are rejected by track_events).
-- Mirror: src/lib/analytics/events.ts (EVENT_KEYS). Change both together.
insert into public.analytics_event_catalog (event, surface, allowed_keys) values
  ('shuttle_view', 'marketplace', '{}'),
  ('shuttle_request_submit', 'marketplace', '{}'),
  ('shuttle_request_sent', 'marketplace', '{}')
on conflict (event) do nothing;
