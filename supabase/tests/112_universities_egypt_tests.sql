-- 112: Egypt universities (0123). Requires 0105-0109 + 0123.
select t.as_admin();
delete from t.results where name like 's112: %';
select t.eq('s112: all universities seeded', (select count(*) from places where kind = 'university' and country = 'EG'), 65::bigint);
select t.eq('s112: each university sits in a city', (select count(*) from places u where u.kind = 'university' and not exists (select 1 from places c where c.id = u.parent_id and c.kind = 'city')), 0::bigint);
select t.eq('s112: alias resolves (AUC)', (select slug from places where id = app_private.resolve_place('AUC')), 'american-university-in-cairo');
select t.eq('s112: Arabic name resolves', (select slug from places where id = app_private.resolve_place('جامعة بدر بالقاهرة')), 'badr-university');
select t.eq('s112: new capital city exists', (select count(*) from places where kind = 'city' and slug = 'new-capital'), 1::bigint);
