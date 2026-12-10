// Supabase Edge Function "mail-open": Zählpixel für das Versand-Logbuch.
// Wird von der versendeten Mail als 1×1-Bild geladen (…/functions/v1/mail-open?t=<token>)
// und trägt die Öffnung in public.mail_log ein.
// WICHTIG: beim Anlegen „Verify JWT“ AUSSCHALTEN – Mailprogramme schicken keinen Login mit.
// Nutzt die automatisch vorhandenen Secrets SUPABASE_URL und SUPABASE_SERVICE_ROLE_KEY.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";

const GIF = Uint8Array.from(atob("R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7"), (c) => c.charCodeAt(0));
const pixel = () =>
  new Response(GIF, {
    headers: { "Content-Type": "image/gif", "Cache-Control": "no-store, no-cache, must-revalidate, max-age=0", "Pragma": "no-cache" },
  });

Deno.serve(async (req) => {
  try {
    const t = new URL(req.url).searchParams.get("t") ?? "";
    if (!/^[0-9a-f-]{36}$/i.test(t)) return pixel();
    const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const { data: row } = await sb.from("mail_log").select("id,first_opened_at,open_count").eq("token", t).maybeSingle();
    if (row) {
      const now = new Date().toISOString();
      await sb.from("mail_log").update({
        first_opened_at: row.first_opened_at ?? now,
        last_opened_at: now,
        open_count: (row.open_count ?? 0) + 1,
        last_open_ua: (req.headers.get("user-agent") ?? "").slice(0, 300),
      }).eq("id", row.id);
    }
  } catch (_) { /* Pixel immer ausliefern */ }
  return pixel();
});
