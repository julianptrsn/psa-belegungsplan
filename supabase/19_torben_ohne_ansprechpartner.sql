-- Torben Schmidt: kein Ansprechpartner „Julian Petersen“ mehr im Briefkopf
update public.issuers set contact_name = null where id = 'Torben Schmidt';

-- Bereits erstellte Rechnungen von Torben (z. B. TS-2026-109) ebenfalls bereinigen.
-- file_path = null: das Tool zeigt dann „PDF erzeugen“ und legt ein neues PDF ohne den Namen ab.
update public.invoices
   set issuer_snapshot = issuer_snapshot - 'contact_name',
       file_path = null
 where issuer = 'Torben Schmidt'
   and source = 'tool'
   and issuer_snapshot ? 'contact_name';
