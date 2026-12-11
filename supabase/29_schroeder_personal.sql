-- 29: Sebastian Schröder (Fliesenleger) als Personal statt als Kosten der Wohnung Harrisleer Str. 88 EG
update public.costs
   set unit_id = null, building = null, category = 'personal',
       label = 'Handwerk · Sebastian Schröder', note = 'Fliesenleger · 530 € Lohn + 31 % Abgaben', updated_at = now()
 where label = 'Fliesenleger · Sebastian Schröder';
