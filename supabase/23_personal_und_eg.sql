-- 23: Personal, mein-Monteurzimmer, Harrisleer Str. 88 EG (Renovierung)
-- Einmal im Supabase SQL Editor ausführen. Posten werden nur angelegt, wenn es sie noch nicht gibt.

-- Reinigungslohn laut Abrechnung (Basis für „Reinigung verteilen“)
alter table public.finance_settings add column if not exists clean_budget numeric(10,2);
insert into public.finance_settings (owner, clean_rate, clean_surcharge, clean_budget)
values ('PSA Immobilien', 15, 31, 1570)
on conflict (owner) do update set clean_rate = 15, clean_surcharge = 31, clean_budget = 1570, updated_at = now();

-- Harrisleer Str. 88 EG: Strom als eigene Wohnung „EG (in Renovierung)“ statt verteilter Hauskosten
update public.costs
   set unit_id = 'h88-eg', building = null, label = 'Strom', note = 'EG in Renovierung – keine Miete, nicht vermietbar', updated_at = now()
 where label in ('Strom EG', 'Strom EG (Renovierung) · Harrisleer Str. 88');

-- Personal (Minijobs: Lohn + 31 % Abgaben an die Knappschaft-Bahn-See), ausgezahlt zum Monatsanfang
insert into public.costs (owner, unit_id, category, label, amount, interval, due_day, valid_from, note)
select 'PSA Immobilien', v.unit_id, v.category, v.label, v.amount, v.interval, v.due_day, v.valid_from, v.note
from (values
  (null,     'personal',       'Verwaltung · Torben Schmidt',            786.00, 'monthly', 1, date '2026-12-01', '600 € Lohn + 31 % Abgaben'),
  (null,     'personal',       'Verwaltung · Markus Andresen',           786.00, 'monthly', 1, date '2026-12-01', '600 € Lohn + 31 % Abgaben'),
  (null,     'personal',       'Verwaltung · Tanja Schmidt',             786.00, 'monthly', 1, date '2026-12-01', 'neu · 600 € Lohn + 31 % Abgaben'),
  (null,     'personal',       'Verwaltung · Espen Zemke',               786.00, 'monthly', 1, date '2026-12-01', 'neu · 600 € Lohn + 31 % Abgaben'),
  (null,     'personal',       'Bausparvertrag · Vanessa Zemke',         301.30, 'monthly', 1, date '2026-12-01', '230 € + 31 % Abgaben (Rest ihres Lohns ist Reinigung)'),
  ('h88-eg', 'instandhaltung', 'Fliesenleger · Sebastian Schröder',      694.30, 'monthly', 1, date '2026-12-01', '530 € Lohn + 31 % Abgaben · Renovierung EG – nach Abschluss beenden'),
  (null,     'software',       'mein-Monteurzimmer.de (MABACH)',         357.00, 'yearly', 17, date '2026-11-01', 'jährlich, zuletzt 17.11.2026'),
  (null,     'beratung',       'Steuerberatung Starke + Partner (Schätzung)', 185.00, 'monthly', 2, date '2026-12-01', 'Schätzung aus 2 Rechnungen – nach Auswertung des Jahres anpassen')
) as v(unit_id, category, label, amount, interval, due_day, valid_from, note)
where not exists (select 1 from public.costs c where c.label = v.label);
