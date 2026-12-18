-- 0123: universities of Egypt as places (kind 'university', parent = the city they are in; coordinates borrowed from that city: nearness only).
-- Public (state) universities, the main non-affiliated public ones, and the established private universities. Galala University already exists (0109).
-- Hub pages for universities with no route yet open for users but are noindex until a route exists (app code), so a long list adds no thin pages to Google.
-- NEEDS A NATIVE REVIEW of names/aliases and of which city each campus is assigned to before this is applied. A university with several campuses
-- has one row here (the main campus); branches/campuses can be added later.
-- Adds one city (New Administrative Capital) because several universities sit there.
-- ROLLBACK: update public.routes set origin_place_id = null where origin_place_id in (select id from public.places where kind = 'university' and slug <> 'galala-university');
--           update public.routes set destination_place_id = null where destination_place_id in (select id from public.places where kind = 'university' and slug <> 'galala-university');
--           delete from public.places where kind = 'university' and slug <> 'galala-university'; delete from public.places where kind = 'city' and slug = 'new-capital';
set search_path = public, extensions;

insert into public.places (kind, parent_id, country, slug, name_ar, name_en, lat, lng, sort_order)
select 'city', g.id, 'EG', 'new-capital', 'العاصمة الإدارية الجديدة', 'New Administrative Capital', 30.0286, 31.7347, 20
  from public.places g where g.kind = 'governorate' and g.country = 'EG' and g.slug = 'cairo';

insert into public.places (kind, parent_id, country, slug, name_ar, name_en, lat, lng, sort_order, aliases)
select 'university', c.id, 'EG', v.slug, v.ar, v.en, c.lat, c.lng, 100 + v.ord, v.aliases
  from (values
    (1,  'giza',            'cairo-university',                  'جامعة القاهرة',                          'Cairo University',                          array['cairo uni']),
    (2,  'cairo',           'ain-shams-university',              'جامعة عين شمس',                          'Ain Shams University',                      array[]::text[]),
    (3,  'alexandria',      'alexandria-university',             'جامعة الإسكندرية',                       'Alexandria University',                     array[]::text[]),
    (4,  'mansoura',        'mansoura-university',               'جامعة المنصورة',                         'Mansoura University',                       array[]::text[]),
    (5,  'asyut',           'assiut-university',                 'جامعة أسيوط',                            'Assiut University',                         array['Asyut University']),
    (6,  'tanta',           'tanta-university',                  'جامعة طنطا',                             'Tanta University',                          array[]::text[]),
    (7,  'zagazig',         'zagazig-university',                'جامعة الزقازيق',                         'Zagazig University',                        array[]::text[]),
    (8,  'helwan',          'helwan-university',                 'جامعة حلوان',                            'Helwan University',                         array[]::text[]),
    (9,  'minya',           'minia-university',                  'جامعة المنيا',                           'Minia University',                          array['Minya University']),
    (10, 'shibin-el-kom',   'menoufia-university',               'جامعة المنوفية',                         'Menoufia University',                       array['Monufia University']),
    (11, 'ismailia',        'suez-canal-university',             'جامعة قناة السويس',                      'Suez Canal University',                     array[]::text[]),
    (12, 'qena',            'south-valley-university',           'جامعة جنوب الوادي',                      'South Valley University',                   array[]::text[]),
    (13, 'fayoum',          'fayoum-university',                 'جامعة الفيوم',                           'Fayoum University',                         array[]::text[]),
    (14, 'beni-suef',       'beni-suef-university',              'جامعة بني سويف',                         'Beni Suef University',                      array[]::text[]),
    (15, 'banha',           'benha-university',                  'جامعة بنها',                             'Benha University',                          array[]::text[]),
    (16, 'kafr-el-sheikh',  'kafrelsheikh-university',           'جامعة كفر الشيخ',                        'Kafrelsheikh University',                   array['Kafr El Sheikh University']),
    (17, 'sohag',           'sohag-university',                  'جامعة سوهاج',                            'Sohag University',                          array[]::text[]),
    (18, 'aswan',           'aswan-university',                  'جامعة أسوان',                            'Aswan University',                          array[]::text[]),
    (19, 'damanhur',        'damanhour-university',              'جامعة دمنهور',                           'Damanhour University',                      array['Damanhur University']),
    (20, 'new-damietta',    'damietta-university',               'جامعة دمياط',                            'Damietta University',                       array[]::text[]),
    (21, 'port-said',       'port-said-university',              'جامعة بورسعيد',                          'Port Said University',                      array[]::text[]),
    (22, 'suez',            'suez-university',                   'جامعة السويس',                           'Suez University',                           array[]::text[]),
    (23, 'sadat-city',      'sadat-city-university',             'جامعة مدينة السادات',                    'University of Sadat City',                  array['Sadat City University']),
    (24, 'luxor',           'luxor-university',                  'جامعة الأقصر',                           'Luxor University',                          array[]::text[]),
    (25, 'arish',           'arish-university',                  'جامعة العريش',                           'Arish University',                          array[]::text[]),
    (26, 'kharga',          'new-valley-university',             'جامعة الوادي الجديد',                    'New Valley University',                     array[]::text[]),
    (27, 'marsa-matrouh',   'matrouh-university',                'جامعة مطروح',                            'Matrouh University',                        array[]::text[]),
    (28, 'hurghada',        'red-sea-university',                'جامعة البحر الأحمر',                     'Red Sea University',                        array[]::text[]),
    (29, 'nasr-city',       'al-azhar-university',               'جامعة الأزهر',                           'Al-Azhar University',                       array['Azhar University']),
    (30, 'new-cairo',       'american-university-in-cairo',                          'الجامعة الأمريكية بالقاهرة',             'American University in Cairo',              array['AUC', 'الجامعة الامريكية']),
    (31, 'new-cairo',       'german-university-in-cairo',                             'الجامعة الألمانية بالقاهرة',             'German University in Cairo',                array['GUC', 'الجامعة الالمانية']),
    (32, 'shorouk',         'british-university-in-egypt',                             'الجامعة البريطانية في مصر',              'British University in Egypt',               array['BUE', 'الجامعة البريطانية']),
    (33, 'new-cairo',       'future-university',                 'جامعة المستقبل',                         'Future University in Egypt',                array['FUE', 'جامعة المستقبل في مصر']),
    (34, 'cairo',           'misr-international-university',                             'جامعة مصر الدولية',                      'Misr International University',             array['MIU']),
    (35, '6-october',       'misr-university-for-science-and-technology',                            'جامعة مصر للعلوم والتكنولوجيا',          'Misr University for Science and Technology', array['MUST']),
    (36, '6-october',       'october-6-university',              'جامعة 6 أكتوبر',                         'October 6 University',                      array['O6U', 'جامعة السادس من أكتوبر']),
    (37, '6-october',       'modern-sciences-and-arts-university',                             'جامعة العلوم والآداب الحديثة',           'Modern Sciences and Arts University',       array['MSA', 'جامعة إم إس إيه']),
    (38, '6-october',       'ahram-canadian-university',         'جامعة الأهرام الكندية',                  'Ahram Canadian University',                 array['ACU']),
    (39, 'sheikh-zayed',    'nile-university',                   'جامعة النيل',                            'Nile University',                           array[]::text[]),
    (40, 'badr',            'badr-university',                   'جامعة بدر بالقاهرة',                     'Badr University in Cairo',                  array['BUC', 'جامعة بدر']),
    (41, 'badr',            'egyptian-russian-university',       'الجامعة المصرية الروسية',                'Egyptian Russian University',               array['ERU']),
    (42, 'cairo',           'heliopolis-university',             'جامعة هليوبوليس',                        'Heliopolis University',                     array[]::text[]),
    (43, 'new-cairo',       'canadian-international-college',    'الكلية الكندية الدولية',                 'Canadian International College',            array['CIC']),
    (44, 'gamasa',          'delta-university',                  'جامعة الدلتا للعلوم والتكنولوجيا',       'Delta University for Science and Technology', array['Delta University']),
    (45, 'arish',           'sinai-university',                  'جامعة سيناء',                            'Sinai University',                          array[]::text[]),
    (46, 'shorouk',         'arab-open-university',              'الجامعة العربية المفتوحة',               'Arab Open University',                      array['AOU']),
    (47, 'shorouk',         'french-university-in-egypt',        'الجامعة الفرنسية في مصر',                'French University in Egypt',                array['UFE']),
    (48, 'alexandria',      'pharos-university',                 'جامعة فاروس',                            'Pharos University in Alexandria',           array['PUA']),
    (49, 'new-damietta',    'horus-university',                  'جامعة حورس',                             'Horus University',                          array[]::text[]),
    (50, 'beni-suef',       'nahda-university',                  'جامعة النهضة',                           'Nahda University',                          array['NUB']),
    (51, 'minya',           'deraya-university',                 'جامعة دراية',                            'Deraya University',                         array[]::text[]),
    (52, 'new-asyut',       'sphinx-university',                 'جامعة سفنكس',                            'Sphinx University',                         array[]::text[]),
    (53, '6-october',       'new-giza-university',               'جامعة نيو جيزة',                         'New Giza University',                       array['NGU']),
    (54, 'sadat-city',      'al-ryada-university',               'جامعة الريادة للعلوم والتكنولوجيا',      'Al-Ryada University for Science and Technology', array[]::text[]),
    (55, 'mansoura',        'mansoura-national-university',      'جامعة المنصورة الأهلية',                 'Mansoura National University',              array[]::text[]),
    (56, 'new-capital',     'egypt-university-of-informatics',   'جامعة مصر للمعلوماتية',                  'Egypt University of Informatics',           array['EUI']),
    (57, 'borg-el-arab',    'egypt-japan-university-of-science-and-technology',                           'الجامعة المصرية اليابانية للعلوم والتكنولوجيا', 'Egypt-Japan University of Science and Technology', array['E-JUST', 'EJUST']),
    (58, '6-october',       'zewail-city',                       'مدينة زويل للعلوم والتكنولوجيا',         'Zewail City of Science and Technology',     array['جامعة زويل']),
    (59, 'new-alamein',     'alamein-international-university',  'جامعة العلمين الدولية',                  'Alamein International University',          array['AIU']),
    (60, 'el-tor',          'king-salman-international-university', 'جامعة الملك سلمان الدولية',           'King Salman International University',     array['KSIU']),
    (61, 'alexandria',      'aast-alexandria',                   'الأكاديمية العربية للعلوم والتكنولوجيا - الإسكندرية', 'Arab Academy for Science, Technology - Alexandria', array['AAST']),
    (62, 'cairo',           'egyptian-chinese-university',       'الجامعة المصرية الصينية',                'Egyptian Chinese University',               array['ECU']),
    (63, 'cairo',           'mti-university',                    'جامعة إم تي آي',                         'MTI University',                            array['MTI']),
    (64, '10th-of-ramadan', 'elsewedy-university-of-technology', 'جامعة السويدي للتكنولوجيا',             'Elsewedy University of Technology',         array['Egypt Elsewedy University'])
  ) as v (ord, city, slug, ar, en, aliases)
  join public.places c on c.kind = 'city' and c.country = 'EG' and c.slug = v.city
;

-- Re-derive the ids of existing routes (the trigger recomputes them from the names).
update public.routes set origin_name = origin_name;
