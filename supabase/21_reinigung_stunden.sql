-- 21: Reinigungs-/Personalkosten nach Stunden je Wohnung verteilen
-- Einmal im Supabase SQL Editor ausführen.
alter table public.costs
  add column if not exists hours numeric(6,2),          -- Stunden pro Monat (nur bei Reinigung nach Stunden)
  add column if not exists rate numeric(8,2),           -- Stundenlohn zum Zeitpunkt der Erfassung
  add column if not exists surcharge_pct numeric(5,2);  -- Lohnnebenkosten in % auf den Lohn

alter table public.finance_settings
  add column if not exists clean_rate numeric(8,2),
  add column if not exists clean_surcharge numeric(5,2);
