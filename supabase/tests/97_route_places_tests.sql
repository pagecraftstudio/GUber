-- 97: routes.origin_place_id / destination_place_id derived from names (0106). Requires 01 fixtures (company A u(101)).
select t.as_admin();
delete from t.results where name like 's97: %';
insert into routes (id, company_id, name, origin_name, destination_name) values
  (t.u(97001), t.u(101), 'S97 mixed', 'الفَيُّوم', 'Cairo'),
  (t.u(97002), t.u(101), 'S97 free text', 'Hypothetical Station', 'Giza'),
  (t.u(97003), t.u(101), 'S97 english', ' new  cairo ', 'Alexandria');
create function t.pid97(p_slug text, p_kind text) returns uuid language sql as $$ select id from places where slug = p_slug and kind = p_kind $$;
select t.eq('s97: arabic name resolves to the city', (select origin_place_id from routes where id = t.u(97001)), t.pid97('fayoum', 'city'));
select t.eq('s97: english name resolves (city preferred over governorate)', (select destination_place_id from routes where id = t.u(97001)), t.pid97('cairo', 'city'));
select t.eq('s97: free text stays null', (select origin_place_id from routes where id = t.u(97002)), null::uuid);
select t.eq('s97: other side still resolves', (select destination_place_id from routes where id = t.u(97002)), t.pid97('giza', 'city'));
select t.eq('s97: spacing and case ignored', (select origin_place_id from routes where id = t.u(97003)), t.pid97('new-cairo', 'city'));
update routes set origin_name = 'Aswan' where id = t.u(97002);
select t.eq('s97: update re-resolves', (select origin_place_id from routes where id = t.u(97002)), t.pid97('aswan', 'city'));
update routes set origin_name = 'Nowhere', origin_place_id = t.pid97('cairo', 'city') where id = t.u(97002);
select t.eq('s97: a supplied id cannot be forced', (select origin_place_id from routes where id = t.u(97002)), null::uuid);
select t.as_user(t.u(2));
select t.eq('s97: member inserts a route and gets ids', (with i as (insert into routes (company_id, name, origin_name, destination_name) select company_id, 'S97 member', 'Suez', 'السويس' from my_company limit 1 returning origin_place_id, destination_place_id) select origin_place_id = destination_place_id and origin_place_id is not null from i), true);
select t.as_admin();
