-- 26: Namen der Reinigungskräfte (wird in „Kosten“ angezeigt, solange der Reinigungslohn nicht auf Wohnungen verteilt ist)
alter table public.finance_settings add column if not exists clean_staff text;
update public.finance_settings set clean_staff = 'Zoe Zemke, Frauke Andresen, Vanessa Zemke', updated_at = now() where owner = 'PSA Immobilien';
