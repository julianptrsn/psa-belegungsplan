-- 31: Instandhaltungsbudget wieder entfernen
delete from public.costs where label = 'Instandhaltung & Verbrauch (Budget)';
