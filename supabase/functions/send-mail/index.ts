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
// nodemailer statt denomailer: erzeugt RFC-saubere Kopfzeilen (Date, Message-ID, kodierte Umlaute/Gedankenstriche).
// denomailer-Mails wurden von IONOS/1&1/GMX/web.de mit „554 Reject due to policy restrictions“ (Fall r0735 = fehlerhafte Kopfzeile) abgelehnt.
import nodemailer from "npm:nodemailer@6.9.16";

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
        encoding: "base64",
        content: String(a.base64 || ""),
      }),
    );

    const port = Number(env("SMTP_PORT") || 465);
    const transport = nodemailer.createTransport({
      host: env("SMTP_HOST"), port, secure: port === 465,
      auth: { user: env("SMTP_USER"), pass: env("SMTP_PASS") },
    });
    const fromAddr = (env("MAIL_FROM").match(/<([^>]+)>/)?.[1] || env("MAIL_FROM")).trim();
    const domain = fromAddr.split("@")[1] || "localhost";
    // Empfänger nicht doppelt: wer in An steht, nicht nochmal in CC/BCC
    const seen = new Set(to.map((m) => m.toLowerCase()));
    const ccU = cc.filter((m) => !seen.has(m.toLowerCase()) && seen.add(m.toLowerCase()));
    const bccU = bcc.filter((m) => !seen.has(m.toLowerCase()) && seen.add(m.toLowerCase()));
    const info = await transport.sendMail({
      from: env("MAIL_FROM"),
      to, cc: ccU.length ? ccU : undefined, bcc: bccU.length ? bccU : undefined,
      replyTo: body.replyTo && okMail(body.replyTo) ? body.replyTo : undefined,
      subject: String(body.subject || ""),
      text: String(body.text || ""),
      attachments,
      messageId: `<${crypto.randomUUID()}@${domain}>`,
      date: new Date(),
    });
    transport.close();
    return json({ ok: true, id: info.messageId, accepted: info.accepted, rejected: info.rejected });
  } catch (e) {
    return json({ error: String((e as Error)?.message || e) }, 500);
  }
});
