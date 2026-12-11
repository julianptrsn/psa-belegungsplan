-- 34: Reinigung – Zeiterfassung der Reinigungskräfte + Umstellung auf Wochenstunden
-- Einmal im Supabase SQL Editor ausführen.

-- 1) Recht „Reinigung“ für Mitglieder (Reinigungskräfte sehen dann nur das Menü „Reinigung & Abnahme“)
alter table public.members add column if not exists can_clean boolean not null default false;

create or replace function public.is_cleaner() returns boolean
language sql stable security definer set search_path = public as
$$ select exists (select 1 from members where user_id = auth.uid() and (can_edit or can_clean)) $$;

-- 2) Zeiterfassung: wer hat wann wie lange welche Wohnung gereinigt
create table if not exists public.cleaning_log (
  id uuid primary key default gen_random_uuid(),
  unit_id text not null,
  work_date date not null default current_date,
  minutes int not null check (minutes > 0 and minutes <= 24*60),
  start_time time,
  staff_name text,                         -- Name der Reinigungskraft
  user_id uuid default auth.uid(),         -- wer den Eintrag angelegt hat
  note text,
  created_at timestamptz not null default now()
);
create index if not exists cleaning_log_date on public.cleaning_log(work_date);

alter table public.cleaning_log enable row level security;
drop policy if exists "Reinigung lesen" on public.cleaning_log;
drop policy if exists "Reinigung anlegen" on public.cleaning_log;
drop policy if exists "Reinigung ändern" on public.cleaning_log;
drop policy if exists "Reinigung löschen" on public.cleaning_log;
-- Bearbeiter sehen alles, Reinigungskräfte nur ihre eigenen Einträge
create policy "Reinigung lesen" on public.cleaning_log for select to authenticated
  using (public.is_editor() or user_id = auth.uid());
create policy "Reinigung anlegen" on public.cleaning_log for insert to authenticated
  with check (public.is_cleaner() and (public.is_editor() or user_id = auth.uid()));
create policy "Reinigung ändern" on public.cleaning_log for update to authenticated
  using (public.is_editor() or (user_id = auth.uid() and created_at > now() - interval '14 days'))
  with check (public.is_editor() or user_id = auth.uid());
create policy "Reinigung löschen" on public.cleaning_log for delete to authenticated
  using (public.is_editor() or (user_id = auth.uid() and created_at > now() - interval '14 days'));
do $$ begin alter publication supabase_realtime add table public.cleaning_log; exception when duplicate_object then null; end $$;

-- 3) Bereits eingetragene Reinigungsstunden waren als Stunden pro WOCHE gemeint:
--    in Monatsstunden umrechnen (× 52/12) und Betrag neu berechnen
update public.costs
   set hours  = round(hours * 52 / 12, 2),
       amount = round(round(hours * 52 / 12, 2) * rate * (1 + coalesce(surcharge_pct, 0) / 100), 2),
       label  = 'Reinigung (' || trim(to_char(hours, 'FM990D99')) || ' Std./Woche)',
       note   = trim(to_char(hours, 'FM990D99')) || ' Std./Woche ≈ ' || trim(to_char(round(hours * 52 / 12, 2), 'FM990D99')) || ' Std./Monat',
       updated_at = now()
 where category = 'reinigung' and hours is not null and label not like '%Woche%';
