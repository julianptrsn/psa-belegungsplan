-- Wohnungsabnahmen: Mängel je Wohnung und Datum, mit Fotos. Daraus lässt sich eine Rechnung erstellen.
-- Einmal im Supabase SQL Editor ausführen.

-- 1) Eigenes Recht "Abnahmen" (z. B. für Markus): darf Abnahmen eintragen, sonst nur lesen
alter table public.members add column if not exists can_inspect boolean not null default false;

create or replace function public.is_inspector() returns boolean
language sql stable security definer set search_path = public as
$$ select exists (select 1 from members where user_id = auth.uid() and (can_edit or can_inspect)) $$;

-- 2) Abnahmen
create table if not exists public.inspections (
  id uuid primary key default gen_random_uuid(),
  unit_id text not null,
  inspected_on date not null default current_date,
  booking_id uuid references public.bookings(id) on delete set null,
  company text not null default '',
  notes text not null default '',
  invoice_id uuid references public.invoices(id) on delete set null,
  created_at timestamptz not null default now(),
  created_by uuid default auth.uid(),
  updated_at timestamptz not null default now(),
  updated_by uuid default auth.uid()
);

-- 3) Mängel je Abnahme
create table if not exists public.inspection_items (
  id uuid primary key default gen_random_uuid(),
  inspection_id uuid not null references public.inspections(id) on delete cascade,
  pos int not null default 0,
  title text not null,
  qty numeric(10,2) not null default 1,
  price numeric(10,2),
  vat numeric(5,2) not null default 19,
  note text not null default '',
  photos text[] not null default '{}'
);
create index if not exists inspection_items_insp on public.inspection_items(inspection_id);

drop trigger if exists inspections_touch on public.inspections;
create trigger inspections_touch before update on public.inspections
  for each row execute function public.touch_booking();

alter table public.inspections enable row level security;
alter table public.inspection_items enable row level security;

drop policy if exists "Abnahmen lesen" on public.inspections;
drop policy if exists "Abnahmen anlegen" on public.inspections;
drop policy if exists "Abnahmen ändern" on public.inspections;
drop policy if exists "Abnahmen löschen" on public.inspections;
create policy "Abnahmen lesen" on public.inspections
  for select to authenticated using (public.can_see_unit(unit_id));
create policy "Abnahmen anlegen" on public.inspections
  for insert to authenticated with check (public.is_inspector() and public.can_see_unit(unit_id));
create policy "Abnahmen ändern" on public.inspections
  for update to authenticated
  using (public.is_inspector() and public.can_see_unit(unit_id))
  with check (public.is_inspector() and public.can_see_unit(unit_id));
create policy "Abnahmen löschen" on public.inspections
  for delete to authenticated using (public.is_inspector() and public.can_see_unit(unit_id));

drop policy if exists "Mängel lesen" on public.inspection_items;
drop policy if exists "Mängel anlegen" on public.inspection_items;
drop policy if exists "Mängel ändern" on public.inspection_items;
drop policy if exists "Mängel löschen" on public.inspection_items;
create policy "Mängel lesen" on public.inspection_items
  for select to authenticated using (exists (select 1 from public.inspections i
    where i.id = inspection_id and public.can_see_unit(i.unit_id)));
create policy "Mängel anlegen" on public.inspection_items
  for insert to authenticated with check (public.is_inspector() and exists (select 1 from public.inspections i
    where i.id = inspection_id and public.can_see_unit(i.unit_id)));
create policy "Mängel ändern" on public.inspection_items
  for update to authenticated
  using (public.is_inspector() and exists (select 1 from public.inspections i where i.id = inspection_id and public.can_see_unit(i.unit_id)))
  with check (public.is_inspector() and exists (select 1 from public.inspections i where i.id = inspection_id and public.can_see_unit(i.unit_id)));
create policy "Mängel löschen" on public.inspection_items
  for delete to authenticated using (public.is_inspector() and exists (select 1 from public.inspections i
    where i.id = inspection_id and public.can_see_unit(i.unit_id)));

-- 4) Fotos (privat, nur Bilder, max. 15 MB je Foto)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('abnahmen', 'abnahmen', false, 15728640, array['image/jpeg','image/png','image/webp','image/heic','image/heif'])
on conflict (id) do nothing;

drop policy if exists "Mitglieder sehen Abnahme-Fotos" on storage.objects;
drop policy if exists "Abnahme-Fotos hochladen" on storage.objects;
drop policy if exists "Abnahme-Fotos löschen" on storage.objects;
create policy "Mitglieder sehen Abnahme-Fotos" on storage.objects
  for select to authenticated using (bucket_id = 'abnahmen' and public.is_member());
create policy "Abnahme-Fotos hochladen" on storage.objects
  for insert to authenticated with check (bucket_id = 'abnahmen' and public.is_inspector());
create policy "Abnahme-Fotos löschen" on storage.objects
  for delete to authenticated using (bucket_id = 'abnahmen' and public.is_inspector());

-- 5) Live-Aktualisierung
do $$ begin
  alter publication supabase_realtime add table public.inspections;
exception when duplicate_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.inspection_items;
exception when duplicate_object then null; end $$;

-- 6) Markus das Recht "Abnahmen" geben: im Table Editor → members bei Markus can_inspect = true setzen
--    (oder hier, E-Mail anpassen):
-- update public.members set can_inspect = true
--   where user_id = (select id from auth.users where email = 'markus@beispiel.de');
