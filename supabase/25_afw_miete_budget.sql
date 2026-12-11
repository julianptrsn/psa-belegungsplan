-- 25: Alt Frösleer Weg 2.100 € Miete nach Betten verteilt (OG 6, EG 7, UG 4 = 17 Betten) + Instandhaltungsbudget
update public.costs set amount = 741.18, note = '2.100 € Gesamtmiete an Markus Andresen, nach Betten (6/17)', updated_at = now()
 where unit_id = 'afw-og' and category = 'miete' and valid_to is null;
update public.costs set amount = 864.71, note = '2.100 € Gesamtmiete an Markus Andresen, nach Betten (7/17)', updated_at = now()
 where unit_id = 'afw-eg' and category = 'miete' and valid_to is null;
update public.costs set amount = 494.11, note = '2.100 € Gesamtmiete an Markus Andresen, nach Betten (4/17)', updated_at = now()
 where unit_id = 'afw-ug' and category = 'miete' and valid_to is null;

insert into public.costs (owner, category, label, amount, interval, due_day, valid_from, note)
select 'PSA Immobilien', 'instandhaltung', 'Instandhaltung & Verbrauch (Budget)', 500.00, 'monthly', 15, date '2026-12-01', 'Planwert für Verschleiß, Ersatz und Verbrauchsmaterial'
where not exists (select 1 from public.costs where label = 'Instandhaltung & Verbrauch (Budget)');
