-- 0124: special places inside cities: districts (neighbourhoods), landmarks (sights, malls, resorts, beaches) and transport stations (airports, railway and bus stations).
-- Same table as cities/universities; parent = the city they are in (coordinates borrowed from that city: nearness only). Includes Porto Sokhna (Ain Sokhna).
-- resolve_place: university, then city, then one of these, then governorate (each tier only when exactly one name matches), so a route ending at "Porto Sokhna"
--   or "Cairo Airport" gets a place-keyed route page. Suggestions list them with the city as the subtitle.
-- NEEDS A NATIVE REVIEW of names/aliases/city assignment before applying. Coverage is the well-known places of the main cities and tourist areas, not every
--   place of every city; more are added by later migrations. Rows whose city slug does not exist are skipped by the join (suite 113 checks the count).
-- ROLLBACK: update public.routes set origin_place_id = null where origin_place_id in (select id from public.places where kind in ('district','landmark','station'));
--           update public.routes set destination_place_id = null where destination_place_id in (select id from public.places where kind in ('district','landmark','station'));
--           delete from public.places where kind in ('district','landmark','station'); alter table public.places drop constraint places_kind_check,
--           add constraint places_kind_check check (kind in ('country','governorate','city','university')); re-apply resolve_place and public_place_suggest from 0109.
set search_path = public, extensions;

alter table public.places drop constraint places_kind_check;
alter table public.places add constraint places_kind_check check (kind in ('country', 'governorate', 'city', 'university', 'district', 'landmark', 'station'));

insert into public.places (kind, parent_id, country, slug, name_ar, name_en, lat, lng, sort_order, aliases)
select v.kind, c.id, 'EG', v.slug, v.ar, v.en, c.lat, c.lng, 200 + v.ord, v.aliases
  from (values
    (1, 'cairo', 'station', 'ramses-station', 'محطة مصر (رمسيس)', 'Ramses Station', array['Cairo Railway Station','محطة رمسيس']::text[]),
    (2, 'cairo', 'station', 'cairo-airport', 'مطار القاهرة الدولي', 'Cairo International Airport', array['CAI','مطار القاهرة']::text[]),
    (3, 'cairo', 'station', 'turgoman-garage', 'موقف الترجمان', 'Turgoman Bus Station', array['الترجمان']::text[]),
    (4, 'shubra-el-kheima', 'station', 'abboud-station', 'موقف عبود', 'Abboud Bus Station', array['عبود']::text[]),
    (5, 'giza', 'station', 'giza-station', 'محطة الجيزة', 'Giza Railway Station', array[]::text[]),
    (6, 'giza', 'station', 'sphinx-airport', 'مطار سفنكس الدولي', 'Sphinx International Airport', array['مطار سفنكس']::text[]),
    (7, 'alexandria', 'station', 'alexandria-misr-station', 'محطة مصر بالإسكندرية', 'Alexandria Misr Station', array['محطة مصر الإسكندرية']::text[]),
    (8, 'alexandria', 'station', 'sidi-gaber-station', 'محطة سيدي جابر', 'Sidi Gaber Station', array[]::text[]),
    (9, 'alexandria', 'station', 'moharam-bek-garage', 'موقف محرم بك', 'Moharam Bek Bus Station', array['محرم بك']::text[]),
    (10, 'borg-el-arab', 'station', 'borg-el-arab-airport', 'مطار برج العرب', 'Borg El Arab Airport', array['HBE']::text[]),
    (11, 'sharm-el-sheikh', 'station', 'sharm-el-sheikh-airport', 'مطار شرم الشيخ الدولي', 'Sharm El Sheikh International Airport', array['SSH']::text[]),
    (12, 'hurghada', 'station', 'hurghada-airport', 'مطار الغردقة الدولي', 'Hurghada International Airport', array['HRG']::text[]),
    (13, 'luxor', 'station', 'luxor-airport', 'مطار الأقصر الدولي', 'Luxor International Airport', array['LXR']::text[]),
    (14, 'aswan', 'station', 'aswan-airport', 'مطار أسوان الدولي', 'Aswan International Airport', array['ASW']::text[]),
    (15, 'marsa-alam', 'station', 'marsa-alam-airport', 'مطار مرسى علم الدولي', 'Marsa Alam International Airport', array['RMF']::text[]),
    (16, 'new-alamein', 'station', 'alamein-airport', 'مطار العلمين الدولي', 'Alamein International Airport', array[]::text[]),
    (17, 'tanta', 'station', 'tanta-station', 'محطة قطار طنطا', 'Tanta Railway Station', array[]::text[]),
    (18, 'mansoura', 'station', 'mansoura-station', 'محطة قطار المنصورة', 'Mansoura Railway Station', array[]::text[]),
    (19, 'zagazig', 'station', 'zagazig-station', 'محطة قطار الزقازيق', 'Zagazig Railway Station', array[]::text[]),
    (20, 'banha', 'station', 'banha-station', 'محطة قطار بنها', 'Banha Railway Station', array[]::text[]),
    (21, 'asyut', 'station', 'asyut-station', 'محطة قطار أسيوط', 'Asyut Railway Station', array[]::text[]),
    (22, 'sohag', 'station', 'sohag-station', 'محطة قطار سوهاج', 'Sohag Railway Station', array[]::text[]),
    (23, 'qena', 'station', 'qena-station', 'محطة قطار قنا', 'Qena Railway Station', array[]::text[]),
    (24, 'luxor', 'station', 'luxor-station', 'محطة قطار الأقصر', 'Luxor Railway Station', array[]::text[]),
    (25, 'aswan', 'station', 'aswan-station', 'محطة قطار أسوان', 'Aswan Railway Station', array[]::text[]),
    (26, 'minya', 'station', 'minya-station', 'محطة قطار المنيا', 'Minya Railway Station', array[]::text[]),
    (27, 'beni-suef', 'station', 'beni-suef-station', 'محطة قطار بني سويف', 'Beni Suef Railway Station', array[]::text[]),
    (28, 'ismailia', 'station', 'ismailia-station', 'محطة قطار الإسماعيلية', 'Ismailia Railway Station', array[]::text[]),
    (29, 'cairo', 'landmark', 'tahrir-square', 'ميدان التحرير', 'Tahrir Square', array[]::text[]),
    (30, 'cairo', 'landmark', 'egyptian-museum', 'المتحف المصري', 'Egyptian Museum', array['المتحف المصري بالتحرير']::text[]),
    (31, 'cairo', 'landmark', 'citadel', 'قلعة صلاح الدين', 'Saladin Citadel', array['Citadel of Cairo','القلعة']::text[]),
    (32, 'cairo', 'landmark', 'khan-el-khalili', 'خان الخليلي', 'Khan El Khalili', array[]::text[]),
    (33, 'cairo', 'landmark', 'cairo-tower', 'برج القاهرة', 'Cairo Tower', array[]::text[]),
    (34, 'cairo', 'landmark', 'al-azhar-park', 'حديقة الأزهر', 'Al-Azhar Park', array[]::text[]),
    (35, 'nasr-city', 'landmark', 'city-stars', 'سيتي ستارز', 'City Stars Mall', array['City Stars']::text[]),
    (36, 'nasr-city', 'landmark', 'cairo-stadium', 'ستاد القاهرة الدولي', 'Cairo International Stadium', array[]::text[]),
    (37, 'new-cairo', 'landmark', 'cairo-festival-city', 'كايرو فيستيفال سيتي', 'Cairo Festival City', array[]::text[]),
    (38, 'new-cairo', 'landmark', 'point-90', 'بوينت 90', 'Point 90 Mall', array[]::text[]),
    (39, 'giza', 'landmark', 'pyramids', 'أهرامات الجيزة', 'Pyramids of Giza', array['الأهرامات','Giza Pyramids']::text[]),
    (40, 'haram', 'landmark', 'grand-egyptian-museum', 'المتحف المصري الكبير', 'Grand Egyptian Museum', array['GEM']::text[]),
    (41, '6-october', 'landmark', 'mall-of-egypt', 'مول مصر', 'Mall of Egypt', array[]::text[]),
    (42, '6-october', 'landmark', 'mall-of-arabia', 'مول العرب', 'Mall of Arabia', array[]::text[]),
    (43, 'sheikh-zayed', 'landmark', 'arkan-plaza', 'أركان بلازا', 'Arkan Plaza', array[]::text[]),
    (44, 'alexandria', 'landmark', 'bibliotheca-alexandrina', 'مكتبة الإسكندرية', 'Bibliotheca Alexandrina', array[]::text[]),
    (45, 'alexandria', 'landmark', 'qaitbay-citadel', 'قلعة قايتباي', 'Qaitbay Citadel', array[]::text[]),
    (46, 'alexandria', 'landmark', 'montaza-palace', 'قصر المنتزه', 'Montaza Palace', array[]::text[]),
    (47, 'alexandria', 'landmark', 'san-stefano-grand-plaza', 'سان ستيفانو', 'San Stefano Grand Plaza', array[]::text[]),
    (48, 'alexandria', 'landmark', 'pompeys-pillar', 'عمود السواري', 'Pompey''s Pillar', array[]::text[]),
    (49, 'ain-sokhna', 'landmark', 'porto-sokhna', 'بورتو السخنة', 'Porto Sokhna', array['Porto South Beach','بورتو سوخنة']::text[]),
    (50, 'ain-sokhna', 'landmark', 'la-vista-sokhna', 'لافيستا السخنة', 'La Vista Sokhna', array[]::text[]),
    (51, 'el-alamein', 'landmark', 'sidi-abdel-rahman', 'سيدي عبد الرحمن', 'Sidi Abdel Rahman', array[]::text[]),
    (52, 'el-alamein', 'landmark', 'marassi', 'مراسي', 'Marassi', array[]::text[]),
    (53, 'el-alamein', 'landmark', 'hacienda-bay', 'هاسيندا باي', 'Hacienda Bay', array[]::text[]),
    (54, 'marsa-matrouh', 'landmark', 'cleopatra-beach', 'شاطئ كليوباترا', 'Cleopatra Beach Matrouh', array[]::text[]),
    (55, 'marsa-matrouh', 'landmark', 'agiba-beach', 'شاطئ عجيبة', 'Agiba Beach', array[]::text[]),
    (56, 'sharm-el-sheikh', 'landmark', 'naama-bay', 'خليج نعمة', 'Naama Bay', array[]::text[]),
    (57, 'sharm-el-sheikh', 'landmark', 'sharks-bay', 'خليج القرش', 'Sharks Bay', array[]::text[]),
    (58, 'dahab', 'landmark', 'blue-hole', 'البلو هول', 'Blue Hole Dahab', array[]::text[]),
    (59, 'hurghada', 'landmark', 'sahl-hasheesh', 'سهل حشيش', 'Sahl Hasheesh', array[]::text[]),
    (60, 'hurghada', 'landmark', 'makadi-bay', 'مكادي باي', 'Makadi Bay', array[]::text[]),
    (61, 'luxor', 'landmark', 'karnak-temple', 'معبد الكرنك', 'Karnak Temple', array[]::text[]),
    (62, 'luxor', 'landmark', 'valley-of-the-kings', 'وادي الملوك', 'Valley of the Kings', array[]::text[]),
    (63, 'luxor', 'landmark', 'luxor-temple', 'معبد الأقصر', 'Luxor Temple', array[]::text[]),
    (64, 'aswan', 'landmark', 'philae-temple', 'معبد فيلة', 'Philae Temple', array[]::text[]),
    (65, 'aswan', 'landmark', 'aswan-high-dam', 'السد العالي', 'Aswan High Dam', array[]::text[]),
    (66, 'cairo', 'district', 'zamalek', 'الزمالك', 'Zamalek', array[]::text[]),
    (67, 'cairo', 'district', 'downtown-cairo', 'وسط البلد', 'Downtown Cairo', array['وسط القاهرة']::text[]),
    (68, 'cairo', 'district', 'abbassia', 'العباسية', 'Abbassia', array[]::text[]),
    (69, 'cairo', 'district', 'mokattam', 'المقطم', 'Mokattam', array[]::text[]),
    (70, 'cairo', 'district', 'ain-shams', 'عين شمس', 'Ain Shams District', array[]::text[]),
    (71, 'cairo', 'district', 'matariya', 'المطرية', 'Matariya', array[]::text[]),
    (72, 'cairo', 'district', 'el-marg', 'المرج', 'El Marg', array[]::text[]),
    (73, 'cairo', 'district', 'zeitoun', 'الزيتون', 'Zeitoun', array[]::text[]),
    (74, 'cairo', 'district', 'sayeda-zeinab', 'السيدة زينب', 'Sayeda Zeinab', array[]::text[]),
    (75, 'cairo', 'district', 'garden-city', 'جاردن سيتي', 'Garden City', array[]::text[]),
    (76, 'cairo', 'district', 'shubra', 'شبرا', 'Shubra', array[]::text[]),
    (77, 'cairo', 'district', 'rod-el-farag', 'روض الفرج', 'Rod El Farag', array[]::text[]),
    (78, 'new-cairo', 'district', 'fifth-settlement', 'التجمع الخامس', 'Fifth Settlement', array['التجمع','Tagamoa']::text[]),
    (79, 'new-cairo', 'district', 'katameya', 'القطامية', 'Katameya', array[]::text[]),
    (80, 'new-cairo', 'district', 'golden-square', 'الحي الذهبي', 'Golden Square', array[]::text[]),
    (81, 'giza', 'district', 'faisal', 'فيصل', 'Faisal', array[]::text[]),
    (82, 'giza', 'district', 'agouza', 'العجوزة', 'Agouza', array[]::text[]),
    (83, 'giza', 'district', 'warraq', 'الوراق', 'Warraq', array[]::text[]),
    (84, 'giza', 'district', 'bulaq-dakrour', 'بولاق الدكرور', 'Bulaq Dakrour', array[]::text[]),
    (85, 'giza', 'district', 'smart-village', 'القرية الذكية', 'Smart Village', array[]::text[]),
    (86, 'alexandria', 'district', 'smouha', 'سموحة', 'Smouha', array[]::text[]),
    (87, 'alexandria', 'district', 'sidi-gaber', 'سيدي جابر', 'Sidi Gaber', array[]::text[]),
    (88, 'alexandria', 'district', 'stanley', 'ستانلي', 'Stanley', array[]::text[]),
    (89, 'alexandria', 'district', 'san-stefano', 'سان ستيفانو', 'San Stefano', array[]::text[]),
    (90, 'alexandria', 'district', 'miami', 'ميامي', 'Miami', array[]::text[]),
    (91, 'alexandria', 'district', 'sporting', 'سبورتنج', 'Sporting', array[]::text[]),
    (92, 'alexandria', 'district', 'el-mandara', 'المندرة', 'El Mandara', array[]::text[]),
    (93, 'alexandria', 'district', 'bahary', 'بحري', 'Bahary', array[]::text[]),
    (94, 'alexandria', 'district', 'sidi-bishr', 'سيدي بشر', 'Sidi Bishr', array[]::text[]),
    (95, 'alexandria', 'district', 'roushdy', 'رشدي', 'Roushdy', array[]::text[]),
    (96, 'alexandria', 'district', 'gleem', 'جليم', 'Gleem', array[]::text[]),
    (97, 'alexandria', 'district', 'asafra', 'العصافرة', 'Asafra', array[]::text[]),
    (98, 'alexandria', 'district', 'maamoura', 'المعمورة', 'Maamoura', array[]::text[]),
    (99, 'alexandria', 'district', 'abu-qir', 'أبو قير', 'Abu Qir', array[]::text[]),
    (100, 'alexandria', 'district', 'ibrahimia', 'الإبراهيمية', 'Ibrahimia', array[]::text[]),
    (101, 'hurghada', 'district', 'sakkala', 'السقالة', 'Sakkala', array[]::text[]),
    (102, 'hurghada', 'district', 'el-dahar', 'الدهار', 'El Dahar', array[]::text[]),
    (103, 'sharm-el-sheikh', 'district', 'hadaba', 'الهضبة', 'Hadaba', array[]::text[])
  ) as v (ord, city, kind, slug, ar, en, aliases)
  join public.places c on c.kind = 'city' and c.country = 'EG' and c.slug = v.city;

create or replace function app_private.resolve_place(p_name text) returns uuid language sql stable security definer set search_path = '' as $$
  with k as (select app_private.place_key(p_name) as key),
  hit as (
    select p.id, p.kind from public.places p, k
    where p.is_active and p.kind in ('university', 'city', 'governorate', 'district', 'landmark', 'station') and k.key <> ''
      and (app_private.place_key(p.name_en) = k.key or app_private.place_key(p.name_ar) = k.key
           or exists (select 1 from unnest(p.aliases) a where app_private.place_key(a) = k.key))
  )
  select coalesce(
    (select case when count(*) = 1 then min(id::text)::uuid end from hit where kind = 'university'),
    (select case when count(*) = 1 then min(id::text)::uuid end from hit where kind = 'city'),
    (select case when count(*) = 1 then min(id::text)::uuid end from hit where kind in ('district', 'landmark', 'station')),
    (select case when count(*) = 1 then min(id::text)::uuid end from hit where kind = 'governorate'));
$$;

create or replace function public.public_place_suggest(p_q text, p_limit integer default 8)
returns table (slug text, kind text, name_ar text, name_en text, governorate_ar text, governorate_en text, match text, distance_km integer)
language sql stable security definer set search_path = '' as $$
  with q as (select app_private.place_key(left(coalesce(p_q, ''), 60)) as k),
  cand as (
    select p.id, p.kind, p.slug, p.name_ar, p.name_en, p.lat, p.lng, p.parent_id,
           app_private.place_key(p.name_ar) as ka, app_private.place_key(p.name_en) as ke
      from public.places p
     where p.is_active and p.kind in ('university', 'city', 'governorate', 'district', 'landmark', 'station')
       and not (p.kind = 'governorate' and exists (select 1 from public.places c where c.parent_id = p.id and c.slug = p.slug and c.is_active))
  ),
  txt as (
    select c.*, case when c.ka like q.k || '%' or c.ke like q.k || '%' then 0
                     when c.ka like '%' || q.k || '%' or c.ke like '%' || q.k || '%' then 1 else 2 end as rank,
           greatest(extensions.similarity(c.ka, q.k), extensions.similarity(c.ke, q.k)) as sim
      from cand c, q
     where q.k <> '' and (c.ka like '%' || q.k || '%' or c.ke like '%' || q.k || '%'
                          or (length(q.k) >= 4 and greatest(extensions.similarity(c.ka, q.k), extensions.similarity(c.ke, q.k)) >= 0.25))
     order by rank, sim desc, (c.kind = 'city') desc, c.name_en
     limit least(greatest(coalesce(p_limit, 8), 1), 12)
  ),
  anchor as (select * from txt order by rank, sim desc, (kind = 'city') desc, name_en limit 1),
  near as (
    select c.*, round(6371 * 2 * asin(sqrt(least(1, power(sin(radians(c.lat - a.lat) / 2), 2)
             + cos(radians(a.lat)) * cos(radians(c.lat)) * power(sin(radians(c.lng - a.lng) / 2), 2)))))::integer as km
      from cand c cross join anchor a
     where c.kind = 'city' and c.id <> a.id and c.lat is not null and a.lat is not null
       and c.id not in (select id from txt)
     order by km, c.name_en
     limit 4
  ),
  allrows as (
    select id, kind, slug, name_ar, name_en, parent_id, 'text'::text as match, null::integer as km, 0 as ord, rank, sim from txt
    union all select id, kind, slug, name_ar, name_en, parent_id, 'near', km, 1, 0, 0 from near where km <= 120
  )
  select r.slug, r.kind, r.name_ar, r.name_en,
         case when r.kind not in ('governorate', 'country') then g.name_ar else r.name_ar end, case when r.kind not in ('governorate', 'country') then g.name_en else r.name_en end,
         r.match, r.km
    from allrows r left join public.places g on g.id = r.parent_id
   order by r.ord, r.rank, r.sim desc, r.km nulls first, r.name_en
$$;

-- Re-derive the ids of existing routes (the trigger recomputes them from the names).
update public.routes set origin_name = origin_name;
