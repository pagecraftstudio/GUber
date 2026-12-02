-- 0094: Continuous Shuttle S8c (DB part) - EN/AR texts for the nine shuttle notices and the switch that makes them live. Builds on 0092 (producers, catalogue).
-- Until now enqueue_notification() ignored the shuttle events (is_live = false). After this migration the producers of 0092 start to reach inboxes.
-- Plain text only (never HTML); {{name}} values come from the producers of 0092 and are filled by render_notice(), which expands a placeholder once and never twice.
-- A missing value ({{reason}} of a rejection without a reason) renders empty, so the sentences end cleanly. The Arabic is a DRAFT for the named reviewer: it ships live, edit it
-- by updating notification_templates rows (company_id is null = platform text; a company can override with its own row).
-- ROLLBACK: update notification_events set is_live = false where key like 'shuttle.%'; delete from notification_templates where company_id is null and key like 'shuttle.%';
-- RUNNER NOTE: apply after 0092. Nothing reads these rows except enqueue_notification().
set search_path = public, extensions;

insert into notification_templates (company_id, key, channel, locale, subject, body) values
  (null, 'shuttle.request_received',  'in_app', 'en', 'New shuttle request', '{{name}} asked for {{seats}} seat(s). Open the requests board to confirm or reject.'),
  (null, 'shuttle.request_received',  'in_app', 'ar', 'طلب مقعد جديد في الشاتل', 'طلب {{name}} عدد {{seats}} مقعد. افتح لوحة الطلبات للتأكيد أو الرفض.'),
  (null, 'shuttle.booking_confirmed', 'in_app', 'en', 'Your shuttle seat is confirmed', '{{seats}} seat(s) from {{from}} to {{to}}. Show your ticket when you board.'),
  (null, 'shuttle.booking_confirmed', 'in_app', 'ar', 'تم تأكيد مقعدك في الشاتل', '{{seats}} مقعد من {{from}} إلى {{to}}. أظهر تذكرتك عند الصعود.'),
  (null, 'shuttle.booking_rejected',  'in_app', 'en', 'Your shuttle request was not accepted', '{{seats}} seat(s) from {{from}} to {{to}} could not be confirmed. {{reason}}'),
  (null, 'shuttle.booking_rejected',  'in_app', 'ar', 'لم يتم قبول طلبك في الشاتل', 'تعذّر تأكيد {{seats}} مقعد من {{from}} إلى {{to}}. {{reason}}'),
  (null, 'shuttle.booking_expired',   'in_app', 'en', 'Your shuttle request expired', 'Nobody answered your request for {{seats}} seat(s) from {{from}} to {{to}} in time. You can ask again.'),
  (null, 'shuttle.booking_expired',   'in_app', 'ar', 'انتهت مهلة طلبك في الشاتل', 'لم يتم الرد على طلبك لعدد {{seats}} مقعد من {{from}} إلى {{to}} في الوقت المناسب. يمكنك الطلب مرة أخرى.'),
  (null, 'shuttle.vehicle_changed',   'in_app', 'en', 'Your shuttle bus was replaced', 'Your booking now rides on bus {{plate}}. Your ticket is still valid.'),
  (null, 'shuttle.vehicle_changed',   'in_app', 'ar', 'تم استبدال حافلة الشاتل', 'أصبح حجزك على الحافلة {{plate}}. تذكرتك ما زالت صالحة.'),
  (null, 'shuttle.driver_changed',    'in_app', 'en', 'Shuttle driver changed', 'Bus {{plate}} now has a new driver: {{driver}}.'),
  (null, 'shuttle.driver_changed',    'in_app', 'ar', 'تم تغيير سائق الشاتل', 'الحافلة {{plate}} لها الآن سائق جديد: {{driver}}.'),
  (null, 'shuttle.payment_due',       'in_app', 'en', 'You still owe the shuttle fare', 'You got off and {{amount}} is still unpaid. Please pay the driver or the office.'),
  (null, 'shuttle.payment_due',       'in_app', 'ar', 'ما زال عليك أجرة الشاتل', 'نزلت من الحافلة وما زال مبلغ {{amount}} غير مدفوع. يرجى الدفع للسائق أو للمكتب.'),
  (null, 'shuttle.leg_overdue',       'in_app', 'en', 'A shuttle bus is running late', 'Bus {{plate}} has been on the road for {{minutes}} minutes. Check with the driver.'),
  (null, 'shuttle.leg_overdue',       'in_app', 'ar', 'حافلة شاتل متأخرة', 'الحافلة {{plate}} على الطريق منذ {{minutes}} دقيقة. تواصل مع السائق.'),
  (null, 'shuttle.halted',            'in_app', 'en', 'A shuttle bus stopped on the road', 'Bus {{plate}} was halted. {{reason}} Send a replacement bus from the assignments page.'),
  (null, 'shuttle.halted',            'in_app', 'ar', 'توقفت حافلة شاتل على الطريق', 'تم إيقاف الحافلة {{plate}}. {{reason}} أرسل حافلة بديلة من صفحة التكليفات.');

update notification_events set is_live = true where key like 'shuttle.%';
