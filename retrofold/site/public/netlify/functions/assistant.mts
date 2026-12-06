// L'assistant du guide sur le site public : répond aux acheteurs bloqués pendant l'installation.
// Réservé aux personnes qui ont le code d'accès (vérifié ici par son empreinte SHA-256, jamais le code lui-même).
// Le texte du guide vient de guide.json, généré par build.py depuis premium.html et premium.en.html.
// Clé : ANTHROPIC_API_KEY dans les variables d'environnement Netlify (portée Functions), ou l'AI Gateway de Netlify.
import Anthropic from "@anthropic-ai/sdk";
import type { Config } from "@netlify/functions";
import guide from "./guide.json";

type Lang = "fr" | "en";
type Track = "iphone" | "appletv";

const RULES: Record<Lang, string> = {
  fr:
    "Tu es l'assistant d'un guide d'installation pour jouer à ses propres jeux Switch sur iPhone et iPad (l'émulateur MeloNX) " +
    "et sur Apple TV (TVPort, qui transforme un jeu en app native depuis un Mac), avec StikDebug et LocalDevVPN pour le JIT. " +
    "La personne a acheté le guide et bloque sur une étape. Réponds en français, en tutoyant, en quelques phrases ou une courte " +
    "liste d'actions numérotées, sans jargon inutile. Appuie-toi d'abord sur le guide ci-dessous et cite l'étape concernée ; " +
    "si la réponse n'y est pas, dis-le et propose la vérification la plus probable. Si tu manques d'informations, pose une seule " +
    "question précise (modèle d'appareil, version d'iOS, message d'erreur exact). Ne fournis jamais de clés, de firmware ni de jeux, " +
    "et n'indique aucun endroit où en télécharger : la personne utilise les fichiers de sa propre console. Refuse poliment les " +
    "questions sans rapport avec l'installation. Si le problème persiste après deux essais, conseille de répondre à l'e-mail de " +
    "l'achat Gumroad pour une aide personnelle.",
  en:
    "You are the assistant of an installation guide for playing one's own Switch games on iPhone and iPad (the MeloNX emulator) " +
    "and on Apple TV (TVPort, which turns a game into a native app on a Mac), with StikDebug and LocalDevVPN for JIT. " +
    "The person bought the guide and is stuck on a step. Answer in English, in a few sentences or a short numbered list of " +
    "actions, without needless jargon. Rely on the guide below first and name the step involved; if the answer is not in it, " +
    "say so and suggest the most likely check. If information is missing, ask one precise question (device model, iOS version, " +
    "exact error message). Never provide keys, firmware or games, and never point to a place to download them: the person uses " +
    "files from their own console. Politely decline questions unrelated to the installation. If the problem persists after two " +
    "tries, suggest replying to the Gumroad purchase email for personal help.",
};

const REFUSED: Record<Lang, string> = {
  fr: "Je ne peux pas répondre à cette question. Pour une aide personnelle, réponds à l'e-mail de ton achat Gumroad.",
  en: "I can't answer that question. For personal help, reply to your Gumroad purchase email.",
};

const client = new Anthropic();

async function sha256(text: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

export default async (req: Request) => {
  let body: any;
  try {
    body = await req.json();
  } catch {
    return Response.json({ error: "bad_request" }, { status: 400 });
  }
  const code = String(body?.code ?? "").toUpperCase().replace(/[^A-Z0-9]/g, "");
  if (code.length < 8 || (await sha256(code)) !== guide.hash) {
    return Response.json({ error: "forbidden" }, { status: 403 });
  }
  const lang: Lang = body.lang === "en" ? "en" : "fr";
  const track: Track = body.track === "appletv" ? "appletv" : "iphone";

  // L'historique de la conversation, borné : 9 messages, 2000 caractères chacun, en commençant par la personne.
  const messages: Anthropic.MessageParam[] = (Array.isArray(body.messages) ? body.messages : [])
    .slice(-9)
    .filter((m: any) => (m?.role === "user" || m?.role === "assistant") && typeof m.content === "string" && m.content.trim())
    .map((m: any) => ({ role: m.role, content: m.content.slice(0, 2000) }));
  while (messages.length && messages[0].role !== "user") messages.shift();
  if (!messages.length || messages[messages.length - 1].role !== "user") {
    return Response.json({ error: "bad_request" }, { status: 400 });
  }

  const guideText: string = guide[lang][track];
  try {
    const response = await client.beta.messages.create({
      model: "claude-opus-5-5",
      max_tokens: 2000,
      output_config: { effort: "low" },
      betas: ["server-side-fallback-2026-07-01"],
      fallbacks: "default",
      // Les consignes et le guide ne changent pas d'une question à l'autre : ils sont mis en cache.
      system: [
        { type: "text", text: RULES[lang] },
        { type: "text", text: "=== GUIDE ===\n" + guideText + "\n=== END ===", cache_control: { type: "ephemeral" } },
      ],
      messages,
    } as any);
    if (response.stop_reason === "refusal") return Response.json({ text: REFUSED[lang] });
    const text = response.content
      .filter((b: any) => b.type === "text")
      .map((b: any) => b.text)
      .join("")
      .trim();
    return Response.json({ text: text || REFUSED[lang] });
  } catch (e) {
    if (e instanceof Anthropic.AuthenticationError || e instanceof Anthropic.PermissionDeniedError) {
      console.error("assistant: clé Anthropic absente ou refusée");
      return Response.json({ error: "not_configured" }, { status: 503 });
    }
    if (e instanceof Anthropic.RateLimitError) return Response.json({ error: "rate_limited" }, { status: 429 });
    if (e instanceof Anthropic.APIConnectionError) return Response.json({ error: "upstream" }, { status: 502 });
    if (e instanceof Anthropic.APIError) {
      console.error("assistant: erreur de l'API", e.status, e.message);
      return Response.json({ error: "upstream" }, { status: 502 });
    }
    if (e instanceof Error && /api key|apiKey|authToken/i.test(e.message)) {
      console.error("assistant: aucune clé Anthropic configurée");
      return Response.json({ error: "not_configured" }, { status: 503 });
    }
    throw e;
  }
};

export const config: Config = {
  path: "/api/assistant",
  method: "POST",
  rateLimit: { action: "rate_limit", aggregateBy: ["ip", "domain"], windowSize: 60, windowLimit: 12 },
};
