-- Buchungen mit nur einer Nacht erlauben (Abreise = letzter Tag, darf also auf dem Anreisetag liegen).
-- Ersetzt die alte Regel "Abreise muss nach der Anreise liegen". Kann gefahrlos mehrfach ausgeführt werden.
alter table public.bookings drop constraint if exists bookings_check;
alter table public.bookings drop constraint if exists bookings_check1;
alter table public.bookings drop constraint if exists bookings_end_after_start;
alter table public.bookings drop constraint if exists bookings_ext_after_start;
alter table public.bookings add constraint bookings_end_after_start
  check (end_original is null or end_original >= start_date);
alter table public.bookings add constraint bookings_ext_after_start
  check (extended_until is null or extended_until >= start_date);
