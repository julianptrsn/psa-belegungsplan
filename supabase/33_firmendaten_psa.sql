-- 33: Firmendaten PSA Immobilien GmbH (werden auf Rechnungen und unter „Daten & Logins“ angezeigt)
update public.issuers
   set register_no = 'HRB 15864 FL',
       register_court = coalesce(nullif(register_court, ''), 'Amtsgericht Flensburg'),
       tax_number = '15/290/37365',
       vat_id = 'DE408602426'
 where id = 'PSA Immobilien';
