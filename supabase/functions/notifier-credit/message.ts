// Texte de la notification : boutique, montant et date.

export type Langue = "ar" | "fr";

export interface Credit {
  boutique: string;
  montant_mru: number;
  saisi_le: string;
}

/** 12500 -> "12 500 MRU", avec l'espace insécable de mru() dans l'appli. */
export function mru(montant: number): string {
  return `${String(montant).replace(/\B(?=(\d{3})+$)/g, "\u202f")} MRU`;
}

/** "23/12/2026 14:05", à l'heure de Nouakchott (UTC toute l'année). */
export function dateCourte(iso: string): string {
  const [jour, heure] = new Date(iso).toISOString().split("T");
  return `${jour.split("-").reverse().join("/")} ${heure.slice(0, 5)}`;
}

export function texte(credit: Credit, langue: Langue): { title: string; body: string } {
  const montant = mru(credit.montant_mru);
  const date = dateCourte(credit.saisi_le);
  return langue === "fr"
    ? { title: credit.boutique, body: `Crédit de ${montant} noté à votre nom le ${date}.` }
    : { title: credit.boutique, body: `سُجّل عليك دين بمبلغ ${montant} بتاريخ ${date}.` };
}
