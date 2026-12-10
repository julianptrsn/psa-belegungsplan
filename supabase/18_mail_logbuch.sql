-- 18: Versand-Logbuch für Rechnungen, Erinnerungen und Mahnungen
-- Eine Zeile je Empfänger und Versand. Öffnungen trägt die Edge Function "mail-open" ein
-- (Zählpixel in der Mail, nur beim direkten Versand über „Jetzt senden“).
create table if not exists public.mail_log (
  id uuid primary key default gen_random_uuid(),
  invoice_id uuid not null references public.invoices(id) on delete cascade,
  batch uuid not null,                       -- gemeinsamer Schlüssel eines Versands
  kind text not null default 'invoice',      -- invoice | reminder | xrechnung
  label text,                                -- z. B. „Rechnung“, „Zahlungserinnerung“, „2. Mahnung“
  how text not null default 'direct',        -- direct (über das Tool) | mailto (eigenes Mailprogramm)
  rcpt text not null,                        -- Empfängeradresse(n)
  role text not null default 'to',           -- to | cc | mailto
  subject text,
  attachments text[],
  sent_at timestamptz not null default now(),
  sent_by uuid default auth.uid(),
  token uuid unique,                         -- Schlüssel für das Zählpixel (null = keine Öffnungserfassung)
  first_opened_at timestamptz,
  last_opened_at timestamptz,
  open_count int not null default 0,
  last_open_ua text
);
create index if not exists mail_log_invoice on public.mail_log(invoice_id, sent_at);

alter table public.mail_log enable row level security;
drop policy if exists "Logbuch lesen" on public.mail_log;
drop policy if exists "Logbuch schreiben" on public.mail_log;
-- lesen darf, wer die Rechnung sehen darf (RLS der Rechnungen greift in der Unterabfrage)
create policy "Logbuch lesen" on public.mail_log
  for select to authenticated using (exists (select 1 from public.invoices i where i.id = invoice_id));
create policy "Logbuch schreiben" on public.mail_log
  for insert to authenticated with check (public.is_editor());
-- Öffnungen schreibt nur die Edge Function (Service-Rolle) – kein update/delete für Nutzer

do $$ begin
  alter publication supabase_realtime add table public.mail_log;
exception when duplicate_object then null; end $$;
