-- 27: Reinigungslohn je Person (für die Anzeige unter Personal)
update public.finance_settings
   set clean_staff = 'Zoe Zemke: 600, Frauke Andresen: 600, Vanessa Zemke: 370', clean_budget = 1570, updated_at = now()
 where owner = 'PSA Immobilien';
