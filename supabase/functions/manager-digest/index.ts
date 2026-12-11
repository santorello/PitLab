import { createClient } from "jsr:@supabase/supabase-js@2";

// Riepilogo serale ai gestori di pista: chi arriva oggi + iscrizioni nuove agli
// eventi (ultime 24 h). Una email per gestore, solo se ci sono novita'.
//
// Chiamata da pg_cron (delta 2026-11-30-gestori-C-cron.sql) con l'header
// x-cron-secret: il valore vive solo nel Vault del DB e lo verifica
// cron_secret_ok(), cosi' non c'e' nessun secret da copiare a mano. verify_jwt = false.
// Body opzionale:
//   {"dry_run": true}        compone le email ma non invia (le restituisce)
//   {"only_user": "<uuid>"}  limita l'invio a un solo gestore (per le prove)
// Secret: RESEND_API_KEY (senza: nessun invio),
// DIGEST_FROM (mittente verificato su Resend), APP_URL (default pitlap.app).

type Row = {
  user_id: string;
  email: string;
  display_name: string;
  unsubscribe_token: string;
  track_name: string;
  track_slug: string;
  arrivals: { name: string; status: string }[];
  events: {
    title: string;
    start_at: string;
    going: number;
    maybe: number;
    new_names: string[];
  }[];
};

const esc = (s: unknown) =>
  String(s ?? "").replace(/[&<>"']/g, (c) =>
    ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]!
  );

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });

const when = (iso: string) =>
  new Date(iso).toLocaleString("it-IT", {
    timeZone: "Europe/Rome",
    weekday: "short",
    day: "numeric",
    month: "short",
    hour: "2-digit",
    minute: "2-digit",
  });

function render(name: string, rows: Row[], appUrl: string, unsubUrl: string) {
  const blocks = rows.map((r) => {
    const coming = r.arrivals.filter((a) => a.status === "coming");
    const maybe = r.arrivals.filter((a) => a.status === "maybe");
    const arrivals = r.arrivals.length === 0 ? "" : `
      <p style="margin:12px 0 4px;font-weight:700">Oggi in pista</p>
      <ul style="margin:0;padding-left:18px">
        ${coming.map((a) => `<li>${esc(a.name)} — in arrivo</li>`).join("")}
        ${maybe.map((a) => `<li>${esc(a.name)} — forse</li>`).join("")}
      </ul>`;
    const events = r.events.length === 0 ? "" : `
      <p style="margin:12px 0 4px;font-weight:700">Iscrizioni agli eventi</p>
      <ul style="margin:0;padding-left:18px">
        ${r.events.map((e) => `<li><b>${esc(e.title)}</b> (${esc(when(e.start_at))}):
          ${e.going} iscritti${e.maybe ? `, ${e.maybe} forse` : ""}${
            e.new_names.length ? `<br><span style="color:#667085">Nuovi: ${e.new_names.map(esc).join(", ")}</span>` : ""
          }</li>`).join("")}
      </ul>`;
    return `
      <div style="border:1px solid #E4E7EC;border-radius:12px;padding:16px;margin:16px 0">
        <a href="${appUrl}/track/${esc(r.track_slug)}" style="font-size:18px;font-weight:800;color:#101828;text-decoration:none">${esc(r.track_name)}</a>
        ${arrivals}${events}
      </div>`;
  }).join("");

  return `<!doctype html><html lang="it"><body style="margin:0;background:#F7F5F0;font-family:Arial,Helvetica,sans-serif;color:#101828">
  <div style="max-width:560px;margin:0 auto;padding:24px">
    <p style="font-size:20px;font-weight:800;margin:0">Pit<span style="color:#F97316">Lap</span></p>
    <p style="margin:16px 0 0">Ciao ${esc(name)}, ecco le novità di oggi sulle tue piste.</p>
    ${blocks}
    <p><a href="${appUrl}/manager" style="display:inline-block;background:#F97316;color:#fff;padding:10px 18px;border-radius:999px;text-decoration:none;font-weight:700">Apri Gestione</a></p>
    <p style="font-size:12px;color:#667085;margin-top:24px">Ricevi questa email perché gestisci una pista su PitLap.
    Puoi <a href="${unsubUrl}" style="color:#667085">disattivare il riepilogo</a> qui o da Gestione, nell'app.</p>
  </div></body></html>`;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405 });
  const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
  const supabase = createClient(supabaseUrl, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const { data: ok } = await supabase.rpc("cron_secret_ok", {
    p_secret: req.headers.get("x-cron-secret") ?? "",
  });
  if (ok !== true) return new Response("Unauthorized", { status: 401 });

  const body = await req.json().catch(() => ({}));
  const dryRun = body?.dry_run === true;
  const onlyUser = typeof body?.only_user === "string" ? body.only_user : null;
  const since = new Date(Date.now() - 24 * 3600 * 1000).toISOString();
  const { data, error } = await supabase.rpc("manager_digest_rows", { p_since: since });
  if (error) return json({ error: error.message }, 500);

  const byUser = new Map<string, Row[]>();
  for (const r of (data ?? []) as Row[]) {
    if (onlyUser && r.user_id !== onlyUser) continue;
    byUser.set(r.user_id, [...(byUser.get(r.user_id) ?? []), r]);
  }

  const appUrl = Deno.env.get("APP_URL") ?? "https://pitlap.app";
  const from = Deno.env.get("DIGEST_FROM") ?? "PitLap <noreply@pitlap.app>";
  const resendKey = Deno.env.get("RESEND_API_KEY");
  const results = [];
  for (const rows of byUser.values()) {
    const first = rows[0];
    const unsubUrl = `${supabaseUrl}/functions/v1/email-unsubscribe?t=${first.unsubscribe_token}`;
    const subject = `PitLap · novità di oggi: ${rows.map((r) => r.track_name).join(", ")}`;
    const html = render(first.display_name, rows, appUrl, unsubUrl);
    const to = first.email.replace(/^(.{2}).*(@.*)$/, "$1…$2");
    if (dryRun || !resendKey) {
      results.push({ to, subject, sent: false, reason: dryRun ? "dry_run" : "RESEND_API_KEY mancante", html: dryRun ? html : undefined });
      continue;
    }
    const r = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: { Authorization: `Bearer ${resendKey}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        from,
        to: [first.email],
        subject,
        html,
        headers: {
          "List-Unsubscribe": `<${unsubUrl}>`,
          "List-Unsubscribe-Post": "List-Unsubscribe=One-Click",
        },
      }),
    });
    if (!r.ok) console.error("Resend error", r.status, await r.text());
    results.push({ to, subject, sent: r.ok, status: r.status });
  }
  return json({ recipients: byUser.size, results });
});
