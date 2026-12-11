-- 30: Sebastian Schröder nur nach Bedarf – im Schnitt 300 € pro Monat einplanen
update public.costs
   set amount = 300.00, note = 'Fliesenleger nach Bedarf · Planwert Ø 300 € pro Monat', updated_at = now()
 where label = 'Handwerk · Sebastian Schröder';
