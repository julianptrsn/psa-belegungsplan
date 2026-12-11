-- 28: Internet Alt Frösleer Weg 18 A = ein Telekom-Anschluss (62,89 €/Monat) für das ganze Haus
-- ersetzt die bisherigen 3 × 25 € je Wohnung; wird gleichmäßig auf OG, EG und UG verteilt
delete from public.costs where unit_id in ('afw-og','afw-eg','afw-ug') and category = 'internet';

insert into public.costs (owner, building, category, label, amount, interval, due_day, valid_from, note)
select 'PSA Immobilien', 'Alt Frösleer Weg 18 A', 'internet', 'Internet Telekom', 62.89, 'monthly', 15, date '2026-12-01', 'Festnetz-Vertragskonto 5628536549'
where not exists (select 1 from public.costs where building = 'Alt Frösleer Weg 18 A' and category = 'internet');
