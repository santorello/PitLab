import { createClient } from "jsr:@supabase/supabase-js@2";

// Disiscrizione dal riepilogo email dei gestori: link nell'email (GET) e
// List-Unsubscribe one-click (POST). verify_jwt = false.
// ponytail: risposta in testo semplice (Supabase non serve HTML dalle funzioni);
// e' reversibile dall'interruttore in Gestione, quindi niente pagina di conferma.

const text = (body: string, status = 200) =>
  new Response(body, { status, headers: { "Content-Type": "text/plain; charset=utf-8" } });

Deno.serve(async (req) => {
  const token = new URL(req.url).searchParams.get("t") ?? "";
  if (!/^[0-9a-f-]{36}$/i.test(token)) return text("Link non valido.", 400);

  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  );
  const { data, error } = await supabase.rpc("email_unsubscribe", { p_token: token });
  if (error) {
    console.error("email_unsubscribe", error.message);
    return text("Qualcosa è andato storto, riprova più tardi.", 500);
  }
  return text(
    data
      ? "Fatto: non riceverai più il riepilogo email di PitLap.\nPuoi riattivarlo quando vuoi da Gestione, nell'app."
      : "Link non valido o già usato.",
  );
});
