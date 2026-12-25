// Envoie au client la notification « un crédit a été noté à votre nom ».
// Appelée par le déclencheur annoncer_credit (migration 0008), jamais par l'appli.
//
// Secret à créer dans Supabase › Edge Functions › Secrets :
//   FCM_SERVICE_ACCOUNT : le fichier JSON du compte de service Firebase.
// À déployer sans vérification de JWT : c'est x-carnet-secret qui protège l'appel.

import { type Credit, type Langue, texte } from "./message.ts";

interface CompteService {
  project_id: string;
  client_email: string;
  private_key: string;
}

interface Envoi extends Credit {
  appareils: { fid: string; langue: Langue }[];
}

/** Appelle une fonction SQL réservée au serveur. */
async function rpc<T>(nom: string, params: Record<string, unknown>): Promise<T> {
  const nouvelles = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}");
  const cle: string | undefined = nouvelles.default ?? Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!cle) throw new Error("Clé secrète Supabase absente");
  const headers: Record<string, string> = { "Content-Type": "application/json", apikey: cle };
  // Les anciennes clés sont des JWT, attendus aussi dans Authorization.
  if (cle.startsWith("eyJ")) headers.Authorization = `Bearer ${cle}`;
  const r = await fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/rpc/${nom}`, {
    method: "POST",
    headers,
    body: JSON.stringify(params),
  });
  if (!r.ok) throw new Error(`${nom} : ${r.status} ${await r.text()}`);
  const corps = await r.text();
  return (corps ? JSON.parse(corps) : null) as T;
}

function base64url(donnees: string | ArrayBuffer): string {
  const octets = typeof donnees === "string"
    ? new TextEncoder().encode(donnees)
    : new Uint8Array(donnees);
  return btoa(String.fromCharCode(...octets))
    .replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

let jeton: { valeur: string; expire: number } | undefined;

/** Jeton Google d'une heure, obtenu avec le compte de service et gardé en mémoire. */
async function jetonGoogle(compte: CompteService): Promise<string> {
  const maintenant = Math.floor(Date.now() / 1000);
  if (jeton && jeton.expire > maintenant + 60) return jeton.valeur;

  const pem = compte.private_key.replace(/-----[^-]+-----|\s/g, "");
  const cle = await crypto.subtle.importKey(
    "pkcs8",
    Uint8Array.from(atob(pem), (c) => c.charCodeAt(0)),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const contenu = base64url(JSON.stringify({ alg: "RS256", typ: "JWT" })) + "." +
    base64url(JSON.stringify({
      iss: compte.client_email,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: "https://oauth2.googleapis.com/token",
      iat: maintenant,
      exp: maintenant + 3600,
    }));
  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    cle,
    new TextEncoder().encode(contenu),
  );
  const r = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${contenu}.${base64url(signature)}`,
    }),
  });
  if (!r.ok) throw new Error(`Jeton Google : ${r.status} ${await r.text()}`);
  const { access_token, expires_in } = await r.json();
  jeton = { valeur: access_token, expire: maintenant + expires_in };
  return access_token;
}

/** Renvoie vrai si la notification est partie. */
async function envoyer(
  compte: CompteService,
  operationId: string,
  credit: Envoi,
  appareil: Envoi["appareils"][number],
): Promise<boolean> {
  const r = await fetch(
    `https://fcm.googleapis.com/v1/projects/${compte.project_id}/messages:send`,
    {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: `Bearer ${await jetonGoogle(compte)}`,
      },
      body: JSON.stringify({
        message: {
          fid: appareil.fid,
          notification: texte(credit, appareil.langue),
          data: { type: "credit", operation_id: operationId },
          android: {
            priority: "HIGH",
            ttl: "604800s",
            notification: { channel_id: "credits_notes", tag: operationId },
          },
        },
      }),
    },
  );
  if (r.ok) return true;
  const erreur = await r.text();
  if (r.status === 404 && erreur.includes("UNREGISTERED")) {
    await rpc("appareil_perdu", { p_fid: appareil.fid });
  } else {
    console.error(`FCM ${r.status} : ${erreur}`);
  }
  return false;
}

Deno.serve(async (req) => {
  const secret = req.headers.get("x-carnet-secret");
  if (!secret || !(await rpc<boolean>("secret_notifier_valide", { p_secret: secret }))) {
    return new Response("Refusé", { status: 401 });
  }
  // Vérifié avant credit_a_notifier, qui marque le crédit comme annoncé.
  const json = Deno.env.get("FCM_SERVICE_ACCOUNT");
  if (!json) return new Response("FCM_SERVICE_ACCOUNT absent", { status: 503 });
  const compte: CompteService = JSON.parse(json);
  await jetonGoogle(compte);

  const { operation_id } = await req.json();
  const credit = await rpc<Envoi | null>("credit_a_notifier", { p_operation: operation_id });
  if (!credit) return Response.json({ envoyees: 0 });

  const resultats = await Promise.allSettled(
    credit.appareils.map((a) => envoyer(compte, operation_id, credit, a)),
  );
  for (const r of resultats) if (r.status === "rejected") console.error(r.reason);
  return Response.json({
    envoyees: resultats.filter((r) => r.status === "fulfilled" && r.value).length,
  });
});
