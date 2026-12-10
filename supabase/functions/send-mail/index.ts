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
// Mit invoiceId schreibt die Funktion ins Versand-Logbuch (Tabelle mail_log, SQL 18); mit track=true
// bekommt jeder Empfänger ein eigenes Zählpixel (Edge Function "mail-open").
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
    const text = String(body.text || "");
    const subject = String(body.subject || "");
    const esc = (x: string) => x.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    const html = (pixelUrl?: string) =>
      `<!DOCTYPE html><html><body><div style="font-family:Arial,Helvetica,sans-serif;font-size:14px;line-height:1.5;color:#1a1a1a">` +
      esc(text).replace(/\r?\n/g, "<br>\n") + `</div>` +
      (pixelUrl ? `<img src="${pixelUrl}" width="1" height="1" alt="" style="display:block;border:0;width:1px;height:1px">` : "") +
      `</body></html>`;
    const base = {
      from: env("MAIL_FROM"), to, cc: ccU.length ? ccU : undefined,
      replyTo: body.replyTo && okMail(body.replyTo) ? body.replyTo : undefined,
      subject, text, attachments, date: new Date(),
    };
    const msgId = () => `<${crypto.randomUUID()}@${domain}>`;

    // Logbuch: eine Zeile je Empfänger (An + CC); mit Zählpixel, wenn gewünscht
    const invoiceId = typeof body.invoiceId === "string" ? body.invoiceId : "";
    const rcpts = [...to.map((m) => ({ m, role: "to" })), ...ccU.map((m) => ({ m, role: "cc" }))];
    let rows: { rcpt: string; role: string; token: string | null }[] = [];
    let logged = false;
    if (invoiceId) {
      const batch = crypto.randomUUID();
      rows = rcpts.map(({ m, role }) => ({ rcpt: m, role, token: body.track ? crypto.randomUUID() : null }));
      const { error } = await sb.from("mail_log").insert(rows.map((r) => ({
        invoice_id: invoiceId, batch, kind: String(body.kind || "invoice"), label: body.label ? String(body.label) : null,
        how: "direct", rcpt: r.rcpt, role: r.role, subject, token: r.token,
        attachments: attachments.map((x: { filename: string }) => x.filename),
      })));
      logged = !error;
      if (error) rows = rows.map((r) => ({ ...r, token: null })); // Tabelle fehlt o. Ä.: ohne Logbuch weiter senden
    }
    const fnBase = env("SUPABASE_URL").replace(/\/$/, "") + "/functions/v1/mail-open?t=";
    if (rows.some((r) => r.token)) {
      // Jeder Empfänger bekommt die gleiche Mail (gleiche An/CC-Zeilen), aber sein eigenes Zählpixel
      for (const r of rows) {
        await transport.sendMail({ ...base, html: html(r.token ? fnBase + r.token : undefined), messageId: msgId(),
          envelope: { from: fromAddr, to: [r.rcpt] } });
      }
      // Kopie an das eigene Postfach – ohne Pixel, damit eigenes Lesen nicht als Öffnung zählt
      if (bccU.length) await transport.sendMail({ ...base, html: html(), messageId: msgId(), envelope: { from: fromAddr, to: bccU } });
    } else {
      await transport.sendMail({ ...base, bcc: bccU.length ? bccU : undefined, html: html(), messageId: msgId() });
    }
    transport.close();
    return json({ ok: true, logged, tracked: rows.some((r) => r.token) });
  } catch (e) {
    return json({ error: String((e as Error)?.message || e) }, 500);
  }
});
