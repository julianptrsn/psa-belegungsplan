-- 20: Kosten je Wohnung und Liquiditätsplanung
-- Einmal im Supabase SQL Editor ausführen.

-- 1) Kostenposten: je Wohnung (unit_id), je Gebäude (building) oder allgemein (beides leer)
create table if not exists public.costs (
  id uuid primary key default gen_random_uuid(),
  owner text not null default 'PSA Immobilien' check (owner in ('PSA Immobilien','Torben Schmidt')),
  unit_id text,                                   -- Wohnungs-ID wie im Tool, z. B. 'afw-og'
  building text,                                  -- z. B. 'Alt Frösleer Weg 18 A' (wird auf dessen Wohnungen verteilt)
  category text not null default 'sonstiges',     -- miete | strom | internet | muell | nebenkosten | rundfunk | versicherung | reinigung | software | beratung | sonstiges
  label text,
  amount numeric(10,2) not null check (amount >= 0),
  interval text not null default 'monthly' check (interval in ('monthly','quarterly','yearly','once')),
  due_day int not null default 1 check (due_day between 1 and 31),
  valid_from date not null default date_trunc('month', current_date)::date,
  valid_to date,                                  -- letzter Monat, in dem der Posten anfällt (leer = unbefristet)
  note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists costs_owner on public.costs(owner);

-- Sichtbar für Mitglieder, die den Eigentümer sehen dürfen (wie Wohnungen und Buchungen)
create or replace function public.can_see_owner(o text) returns boolean
language plpgsql stable security definer set search_path = public as
$$
declare ok boolean;
begin
  -- Mit Eigentümer-Sichtbarkeit (members.owners): nur freigegebene Eigentümer, sonst alle Mitglieder
  if exists (select 1 from information_schema.columns
             where table_schema = 'public' and table_name = 'members' and column_name = 'owners') then
    execute 'select exists (select 1 from public.members m where m.user_id = auth.uid() and $1 = any(m.owners))' into ok using o;
  else
    select exists (select 1 from public.members m where m.user_id = auth.uid()) into ok;
  end if;
  return coalesce(ok, false);
end
$$;

alter table public.costs enable row level security;
drop policy if exists "Kosten lesen" on public.costs;
drop policy if exists "Kosten anlegen" on public.costs;
drop policy if exists "Kosten ändern" on public.costs;
drop policy if exists "Kosten löschen" on public.costs;
create policy "Kosten lesen"   on public.costs for select to authenticated using (public.can_see_owner(owner));
create policy "Kosten anlegen" on public.costs for insert to authenticated with check (public.is_editor() and public.can_see_owner(owner));
create policy "Kosten ändern"  on public.costs for update to authenticated using (public.is_editor() and public.can_see_owner(owner)) with check (public.is_editor() and public.can_see_owner(owner));
create policy "Kosten löschen" on public.costs for delete to authenticated using (public.is_editor() and public.can_see_owner(owner));

-- 2) Kontostand je Eigentümer (Startwert der Liquiditätsplanung)
create table if not exists public.finance_settings (
  owner text primary key check (owner in ('PSA Immobilien','Torben Schmidt')),
  balance numeric(12,2),
  balance_date date,
  reserve numeric(12,2),                          -- gewünschte Mindestreserve (Warnschwelle)
  updated_at timestamptz not null default now()
);
alter table public.finance_settings enable row level security;
drop policy if exists "Finanzen lesen" on public.finance_settings;
drop policy if exists "Finanzen schreiben" on public.finance_settings;
create policy "Finanzen lesen" on public.finance_settings for select to authenticated using (public.can_see_owner(owner));
create policy "Finanzen schreiben" on public.finance_settings for all to authenticated
  using (public.is_editor() and public.can_see_owner(owner)) with check (public.is_editor() and public.can_see_owner(owner));

do $$ begin alter publication supabase_realtime add table public.costs; exception when duplicate_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.finance_settings; exception when duplicate_object then null; end $$;

-- 3) Startdaten (Stand Dezember 2026) – nur einfügen, wenn noch keine Kosten erfasst sind
insert into public.costs (unit_id, building, category, label, amount, note, valid_from)
select v.unit_id, v.building, v.category, v.label, v.amount, v.note, date '2026-12-01'
from (values
  -- Warmmiete
  ('afw-og', null, 'miete', 'Warmmiete', 847.00, null),
  ('afw-eg', null, 'miete', 'Warmmiete', 988.00, null),
  ('afw-ug', null, 'miete', 'Warmmiete', 565.00, null),
  ('hain-2r',null, 'miete', 'Warmmiete', 660.00, null),
  ('hain-2l',null, 'miete', 'Warmmiete', 660.00, null),
  ('h90-1',  null, 'miete', 'Warmmiete', 777.50, null),
  ('h90-2',  null, 'miete', 'Warmmiete', 777.50, null),
  ('joh',    null, 'miete', 'Warmmiete', 855.00, null),
  ('wag-1',  null, 'miete', 'Warmmiete (Flatmiete)', 1200.00, 'inkl. Strom und Internet'),
  ('bee-1',  null, 'miete', 'Warmmiete', 1650.00, 'inkl. Internet'),
  ('ams-2',  null, 'miete', 'Warmmiete', 1080.00, null),
  ('ams-3',  null, 'miete', 'Warmmiete', 1080.00, null),
  ('h88-1',  null, 'miete', 'Warmmiete', 1550.00, null),
  ('h88-dg', null, 'miete', 'Warmmiete', 1200.00, '2. OG'),
  -- Internet
  ('afw-og', null, 'internet', 'Internet', 25.00, null),
  ('afw-eg', null, 'internet', 'Internet', 25.00, null),
  ('afw-ug', null, 'internet', 'Internet', 25.00, null),
  ('hain-2r',null, 'internet', 'Internet', 25.00, null),
  ('hain-2l',null, 'internet', 'Internet', 25.00, null),
  ('h90-1',  null, 'internet', 'Internet', 25.00, null),
  ('h90-2',  null, 'internet', 'Internet', 25.00, null),
  ('joh',    null, 'internet', 'Internet', 50.00, null),
  ('ams-2',  null, 'internet', 'Internet', 25.00, null),
  ('ams-3',  null, 'internet', 'Internet', 25.00, null),
  ('h88-1',  null, 'internet', 'Internet', 50.00, null),
  -- Strom
  ('afw-og', null, 'strom', 'Strom', 125.00, null),
  ('afw-eg', null, 'strom', 'Strom', 145.00, null),
  ('afw-ug', null, 'strom', 'Strom',  80.00, null),
  ('hain-2r',null, 'strom', 'Strom', 135.00, null),
  ('hain-2l',null, 'strom', 'Strom', 115.00, null),
  ('h90-1',  null, 'strom', 'Strom', 100.00, null),
  ('h90-2',  null, 'strom', 'Strom', 100.00, null),
  ('joh',    null, 'strom', 'Strom', 100.00, null),
  ('bee-1',  null, 'strom', 'Strom', 100.00, null),
  ('ams-2',  null, 'strom', 'Strom', 150.00, null),
  ('ams-3',  null, 'strom', 'Strom', 150.00, null),
  ('h88-1',  null, 'strom', 'Strom', 150.00, null),
  ('h88-dg', null, 'strom', 'Strom', 100.00, '2. OG'),
  -- Gebäudekosten (werden auf die Wohnungen des Hauses verteilt)
  (null, 'Harrisleer Straße 88',  'strom', 'Strom EG', 100.00, 'EG ohne Miete'),
  (null, 'Alt Frösleer Weg 18 A', 'muell', 'Müll',      80.00, null)
) as v(unit_id, building, category, label, amount, note)
where not exists (select 1 from public.costs);
