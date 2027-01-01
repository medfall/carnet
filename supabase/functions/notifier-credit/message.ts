// Texte de la notification : boutique, montant, date, et ce que le client a pris.

export type Langue = "ar" | "fr";

export interface Credit {
  boutique: string;
  montant_mru: number;
  saisi_le: string;
  /** Ce que le client a pris, si le boutiquier l'a écrit. */
  description?: string | null;
}

/** 1250 (MRU) -> "12 500 MRO (1 250 MRU)", comme deuxMonnaies() dans l'appli. */
export function deuxMonnaies(montantMru: number): string {
  const grouper = (n: number) => String(n).replace(/\B(?=(\d{3})+$)/g, "\u202f");
  return `${grouper(montantMru * 10)} MRO (${grouper(montantMru)} MRU)`;
}

/** "23/12/2026 14:05", à l'heure de Nouakchott (UTC toute l'année). */
export function dateCourte(iso: string): string {
  const [jour, heure] = new Date(iso).toISOString().split("T");
  return `${jour.split("-").reverse().join("/")} ${heure.slice(0, 5)}`;
}

const LONGUEUR_MAX = 120;

/** Sur une ligne et coupé s'il est trop long : le détail complet est dans l'appli. */
export function resume(description: string): string {
  const lettres = [...description.replace(/\s+/g, " ").trim()];
  return lettres.length <= LONGUEUR_MAX
    ? lettres.join("")
    : lettres.slice(0, LONGUEUR_MAX - 1).join("").trimEnd() + "…";
}

export function texte(credit: Credit, langue: Langue): { title: string; body: string } {
  // U+2066/U+2069 : se lit de gauche à droite au milieu d'un texte arabe.
  const somme = deuxMonnaies(credit.montant_mru);
  const montant = langue === "ar" ? `\u2066${somme}\u2069` : somme;
  const date = dateCourte(credit.saisi_le);
  const pris = resume(credit.description ?? "");
  if (pris) {
    // Le détail d'abord : une notification repliée ne montre que la première ligne.
    // U+2068/U+2069 : un détail en français reste lisible dans un texte arabe, et inversement.
    const detail = `\u2068${pris}\u2069`;
    return langue === "fr"
      ? { title: credit.boutique, body: `Crédit de ${montant} : ${detail}\nNoté à votre nom le ${date}.` }
      : { title: credit.boutique, body: `دين بمبلغ ${montant}: ${detail}\nسُجّل عليك بتاريخ ${date}.` };
  }
  return langue === "fr"
    ? { title: credit.boutique, body: `Crédit de ${montant} noté à votre nom le ${date}.` }
    : { title: credit.boutique, body: `سُجّل عليك دين بمبلغ ${montant} بتاريخ ${date}.` };
}
