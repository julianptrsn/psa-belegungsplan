// Supabase Edge Function "send-mail": verschickt Rechnungen, Erinnerungen und Mahnungen direkt
// per SMTP über das eigene Postfach (z. B. info@ma-fl.de) – mit PDF/XML im Anhang.
// Nur angemeldete Mitglieder mit Bearbeitungsrecht (members.can_edit) dürfen senden.
//
// Benötigte Secrets (Supabase → Edge Functions → Secrets):
//   SMTP_HOST   z. B. smtp.strato.de / smtp.ionos.de / smtp.gmail.com
//   SMTP_PORT   465 (SSL) – Port 587 und 25 sind bei Supabase gesperrt
//   SMTP_USER   Postfach-Login, z. B. info@ma-fl.de
//   SMTP_PASS   Passwort des Postfachs (bei Google: App-Passwort)
//   MAIL_FROM   Absender, z. B. "PSA Immobilien GmbH <info@ma-fl.de>"
//   MAIL_BCC    optional: Kopie jeder gesendeten Mail, z. B. info@ma-fl.de
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";
import { SMTPClient } from "https://deno.land/x/denomailer@1.6.0/mod.ts";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
const list = (v: unknown) =>
  (Array.isArray(v) ? v : String(v ?? "").split(/[,;]/)).map((x) => String(x).trim()).filter(Boolean);
const okMail = (m: string) => /^[^\s@<>]+@[^\s@<>]+\.[^\s@<>]+$/.test(m);

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const env = (k: string) => Deno.env.get(k) ?? "";
    const configured = !!(env("SMTP_HOST") && env("SMTP_USER") && env("SMTP_PASS") && env("MAIL_FROM"));
    const body = await req.json().catch(() => ({}));

    // Wer ruft auf? Nur Mitglieder mit Bearbeitungsrecht
    // Schlüssel: alter "anon key" oder neuer "publishable key" (je nach Projekt)
    let key = env("SUPABASE_ANON_KEY");
    if (!key) { try { const k = JSON.parse(env("SUPABASE_PUBLISHABLE_KEYS") || "{}"); key = k.default || Object.values(k)[0] || ""; } catch { key = ""; } }
    const auth = req.headers.get("Authorization") ?? "";
    const sb = createClient(env("SUPABASE_URL"), key, { global: { headers: { Authorization: auth } } });
    const { data: u } = await sb.auth.getUser(auth.replace(/^Bearer\s+/i, ""));
    if (!u?.user) return json({ error: "Nicht angemeldet" }, 401);
    const { data: me } = await sb.from("members").select("can_edit").eq("user_id", u.user.id).maybeSingle();
    if (!me?.can_edit) return json({ error: "Keine Berechtigung zum Versenden" }, 403);

    if (body.ping) return json({ ok: true, configured, from: configured ? env("MAIL_FROM") : null });
    if (!configured) return json({ error: "Mailversand ist noch nicht eingerichtet (Secrets fehlen)" }, 400);

    const to = list(body.to), cc = list(body.cc), bcc = [...list(body.bcc), ...list(env("MAIL_BCC"))];
    if (!to.length) return json({ error: "Kein Empfänger" }, 400);
    const bad = [...to, ...cc, ...bcc].filter((m) => !okMail(m));
    if (bad.length) return json({ error: "Ungültige Adresse: " + bad.join(", ") }, 400);
    const attachments = (Array.isArray(body.attachments) ? body.attachments : []).slice(0, 10).map(
      (a: { filename: string; contentType?: string; base64: string }) => ({
        filename: String(a.filename || "Anhang.pdf"),
        contentType: a.contentType || "application/pdf",
        encoding: "base64" as const,
        content: String(a.base64 || ""),
      }),
    );

    const port = Number(env("SMTP_PORT") || 465);
    const client = new SMTPClient({
      connection: { hostname: env("SMTP_HOST"), port, tls: port === 465, auth: { username: env("SMTP_USER"), password: env("SMTP_PASS") } },
    });
    await client.send({
      from: env("MAIL_FROM"),
      to, cc: cc.length ? cc : undefined, bcc: bcc.length ? [...new Set(bcc)] : undefined,
      replyTo: body.replyTo && okMail(body.replyTo) ? body.replyTo : undefined,
      subject: String(body.subject || ""),
      content: String(body.text || ""),
      attachments,
    });
    await client.close();
    return json({ ok: true });
  } catch (e) {
    return json({ error: String((e as Error)?.message || e) }, 500);
  }
});
