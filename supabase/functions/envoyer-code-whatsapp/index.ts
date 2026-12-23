// Envoie le code de connexion par WhatsApp, avec nos propres modèles Meta
// (français ou arabe, phrase de sécurité, expiration 10 min).
// Appelée par Supabase Auth (« Send SMS hook ») à chaque demande de code.
//
// Secrets à définir dans Supabase (Edge Functions › Secrets) :
//   SEND_SMS_HOOK_SECRET  secret affiché par Auth › Hooks (v1,whsec_…)
//   TWILIO_ACCOUNT_SID    AC…
//   TWILIO_AUTH_TOKEN     jeton Twilio (à coller par Med, jamais dans git)
//   TWILIO_MESSAGING_SERVICE_SID  MG… (contient l'expéditeur +222 34787000)
//   TWILIO_CONTENT_SID_FR / TWILIO_CONTENT_SID_AR  HX… des modèles carnet_code_fr / _ar
import { Webhook } from 'npm:standardwebhooks@1.0.0';

const env = (cle: string) => {
  const v = Deno.env.get(cle);
  if (!v) throw new Error(`Secret manquant : ${cle}`);
  return v;
};

const erreur = (message: string, http_code = 500) =>
  new Response(JSON.stringify({ error: { http_code, message } }), {
    status: http_code,
    headers: { 'Content-Type': 'application/json' },
  });

type Charge = {
  user: { phone: string; user_metadata?: Record<string, unknown> };
  sms: { otp: string };
};

Deno.serve(async (req) => {
  const corps = await req.text();
  let charge: Charge;
  try {
    const secret = env('SEND_SMS_HOOK_SECRET').replace('v1,whsec_', '');
    charge = new Webhook(secret).verify(corps, Object.fromEntries(req.headers)) as Charge;
  } catch (_) {
    return erreur('Signature du hook invalide', 401);
  }

  const telephone = charge.user.phone.replace(/^\+/, '');
  const otp = charge.sms.otp;
  // Langue choisie dans l'appli (métadonnée « langue »), arabe par défaut.
  const langue = charge.user.user_metadata?.['langue'] === 'fr' ? 'fr' : 'ar';

  try {
    const sid = env('TWILIO_ACCOUNT_SID');
    const params = new URLSearchParams({
      To: `whatsapp:+${telephone}`,
      MessagingServiceSid: env('TWILIO_MESSAGING_SERVICE_SID'),
      ContentSid: env(langue === 'fr' ? 'TWILIO_CONTENT_SID_FR' : 'TWILIO_CONTENT_SID_AR'),
      ContentVariables: JSON.stringify({ '1': otp }),
    });
    const rep = await fetch(`https://api.twilio.com/2010-04-01/Accounts/${sid}/Messages.json`, {
      method: 'POST',
      headers: {
        Authorization: 'Basic ' + btoa(`${sid}:${env('TWILIO_AUTH_TOKEN')}`),
        'Content-Type': 'application/x-www-form-urlencoded',
      },
      body: params,
    });
    if (!rep.ok) {
      const detail = await rep.text();
      console.error('Twilio a refusé l\'envoi', rep.status, detail);
      return erreur(`Envoi WhatsApp refusé (${rep.status})`);
    }
  } catch (e) {
    console.error(e);
    return erreur(String(e));
  }

  return new Response(JSON.stringify({}), { headers: { 'Content-Type': 'application/json' } });
});
