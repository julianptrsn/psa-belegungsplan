-- 22: Ergänzungen aus dem Kontoauszug PSA (16.11.–10.12.2026)
-- Einmal im Supabase SQL Editor ausführen. Jeder Posten wird nur angelegt, wenn es ihn noch nicht gibt.

insert into public.costs (owner, category, label, amount, interval, due_day, valid_from, note)
select 'PSA Immobilien', v.category, v.label, v.amount, 'monthly', v.due_day, date '2026-12-01', v.note
from (values
  ('bank',         'Kontoführung Nospa',                         48.60, 28, 'Entgeltabschluss zum Monatsende'),
  ('finanzierung', 'Darlehen Markus Andresen (Zins & Tilgung)', 330.00, 28, null),
  ('software',     'Monteurzimmer.de (Listaro)',                 58.11,  9, 'Kunde 415527')
) as v(category, label, amount, due_day, note)
where not exists (select 1 from public.costs c where c.label = v.label);

-- Reinigung: Stundenlohn 15 € und Lohnnebenkosten 31 % (Minijob-Abgaben laut Knappschaft-Bahn-See:
-- 1.377,71 € + 96,64 € auf 4.730 € Löhne im November) als Vorgabe für „Reinigung verteilen“
insert into public.finance_settings (owner, clean_rate, clean_surcharge)
values ('PSA Immobilien', 15, 31)
on conflict (owner) do update set clean_rate = excluded.clean_rate, clean_surcharge = excluded.clean_surcharge, updated_at = now();
