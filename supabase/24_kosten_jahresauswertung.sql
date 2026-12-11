-- 24: Abgleich mit den Kontoumsätzen 01.01.–10.12.2026 (PSA Immobilien)
-- Einmal im Supabase SQL Editor ausführen. Neue Posten werden nur angelegt, wenn es sie noch nicht gibt.

-- 1) Harrisleer Str. 88: Aufteilung laut Überweisungen (1. OG 1.400 €, 2. OG 1.350 €; zusammen unverändert 2.750 €)
update public.costs set amount = 1400.00, updated_at = now() where unit_id = 'h88-1'  and category = 'miete' and valid_to is null;
update public.costs set amount = 1350.00, updated_at = now() where unit_id = 'h88-dg' and category = 'miete' and valid_to is null;

-- 2) Müll Alt Frösleer Weg: ASF GmbH 330,18 € vierteljährlich (Feb/Mai/Aug/Nov) statt 80 € monatlich
update public.costs
   set amount = 330.18, interval = 'quarterly', due_day = 15, valid_from = date '2026-11-01',
       label = 'Müll (ASF)', note = 'Abfallwirtschaft, vierteljährlich Feb/Mai/Aug/Nov', updated_at = now()
 where building = 'Alt Frösleer Weg 18 A' and category = 'muell';

-- 3) Kontoführung: Ø der letzten Monate statt Novemberwert
update public.costs set amount = 40.00, note = 'Ø 31–49 € pro Monat', updated_at = now() where label = 'Kontoführung Nospa';

-- 4) Steuerberatung: fester Monatsbetrag + schwankende Buchhaltungsrechnung (statt Schätzung)
delete from public.costs where label = 'Steuerberatung Starke + Partner (Schätzung)';

insert into public.costs (owner, unit_id, category, label, amount, interval, due_day, valid_from, note)
select 'PSA Immobilien', null, v.category, v.label, v.amount, v.interval, v.due_day, v.valid_from, v.note
from (values
  -- Steuerberatung
  ('beratung',     'Steuerberatung Starke + Partner (fix)',        142.80, 'monthly',   24, date '2026-12-01', 'jeden Monat gleich'),
  ('beratung',     'Steuerberatung Starke + Partner (Buchhaltung)', 223.72, 'monthly',  10, date '2026-12-01', 'schwankt 120–244 €, zuletzt 223,72 €'),
  -- Steuern (Vorauszahlungen)
  ('steuern',      'Körperschaftsteuer-Vorauszahlung',             444.15, 'quarterly', 10, date '2026-12-01', 'Mär/Jun/Sep/Dez'),
  ('steuern',      'Gewerbesteuer-Vorauszahlung (Harrislee)',      367.00, 'quarterly', 15, date '2026-11-01', 'Feb/Mai/Aug/Nov'),
  -- Telefon / Mobilfunk (zusätzlich zum Internet je Wohnung)
  ('internet',     'Telekom Festnetz',                              62.89, 'monthly',    5, date '2026-12-01', 'Vertragskonto 5628536549'),
  ('internet',     'o2 Business',                                   35.11, 'monthly',    9, date '2026-12-01', null),
  -- Versicherungen und Beiträge
  ('versicherung', 'Haftpflicht Provinzial',                       280.35, 'yearly',     2, date '2027-01-01', 'H903933955'),
  ('versicherung', 'Haftpflicht Provinzial (Nachtrag)',             53.59, 'yearly',     5, date '2027-10-01', 'Oktober 2026 zusätzlich abgebucht'),
  ('versicherung', 'Sachversicherung ProTect',                      90.00, 'yearly',     1, date '2027-06-01', '16239760'),
  ('versicherung', 'Berufsgenossenschaft VBG',                     160.21, 'yearly',     2, date '2027-09-01', null),
  ('sonstiges',    'IHK-Beitrag',                                  189.78, 'yearly',    15, date '2027-04-01', null),
  ('sonstiges',    'Bundesanzeiger (Jahresabschluss)',              49.15, 'yearly',    29, date '2027-01-01', null),
  ('rundfunk',     'Rundfunkbeitrag',                               18.36, 'quarterly', 30, date '2026-12-01', 'RF78X683625125, Mär/Jun/Sep/Dez'),
  -- Nebenkostenabrechnungen (Okt. 2026: Johannisstr. −255,43 €, Harrisleer 90 −12,17 € / +52,74 €)
  ('nebenkosten',  'Nebenkostenabrechnungen (Saldo)',              215.00, 'yearly',    26, date '2027-10-01', 'Schätzung nach 2026')
) as v(category, label, amount, interval, due_day, valid_from, note)
where not exists (select 1 from public.costs c where c.label = v.label);
