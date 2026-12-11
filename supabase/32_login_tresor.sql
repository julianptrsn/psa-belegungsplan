-- 32: Login-Tresor (Firmen-Zugänge)
-- Benutzername, Passwort und Notiz werden im Browser mit dem Tresor-Passwort verschlüsselt (AES-256-GCM, Schlüssel per PBKDF2).
-- In der Datenbank liegt davon nur verschlüsselter Text. Das Tresor-Passwort selbst wird nirgends gespeichert.
create table if not exists public.vault (
  id int primary key default 1 check (id = 1),
  salt text not null,
  iterations int not null default 310000,
  check_blob text not null,                    -- verschlüsselter Prüftext zum Testen des Tresor-Passworts
  created_at timestamptz not null default now()
);
create table if not exists public.logins (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  url text,
  category text,
  secret text not null,                        -- verschlüsselt: {user, pass, note}
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.vault enable row level security;
alter table public.logins enable row level security;
drop policy if exists "Tresor" on public.vault;
drop policy if exists "Logins" on public.logins;
-- nur Mitglieder mit Bearbeitungsrechten
create policy "Tresor" on public.vault for all to authenticated using (public.is_editor()) with check (public.is_editor());
create policy "Logins" on public.logins for all to authenticated using (public.is_editor()) with check (public.is_editor());
do $$ begin alter publication supabase_realtime add table public.logins; exception when duplicate_object then null; end $$;
