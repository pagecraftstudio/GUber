-- 113: districts, landmarks and stations (0124). Requires 0105-0109 + 0123 + 0124.
select t.as_admin();
delete from t.results where name like 's113: %';
select t.eq('s113: all special places seeded', (select count(*) from places where kind in ('district', 'landmark', 'station')), 103::bigint);
select t.eq('s113: each sits in a city', (select count(*) from places p where p.kind in ('district', 'landmark', 'station') and not exists (select 1 from places c where c.id = p.parent_id and c.kind = 'city')), 0::bigint);
select t.eq('s113: Porto Sokhna is in Ain Sokhna', (select c.slug from places p join places c on c.id = p.parent_id where p.slug = 'porto-sokhna'), 'ain-sokhna');
select t.eq('s113: route name resolves to the landmark', (select slug from places where id = app_private.resolve_place('Porto Sokhna')), 'porto-sokhna');
select t.eq('s113: a city still wins over a district of the same text tier', (select slug from places where id = app_private.resolve_place('Cairo')), 'cairo');
select t.eq('s113: airport alias resolves', (select slug from places where id = app_private.resolve_place('CAI')), 'cairo-airport');
select t.eq('s113: suggest finds Porto with its city', (select governorate_en from public.public_place_suggest('porto', 3) where slug = 'porto-sokhna'), 'Ain Sokhna');
