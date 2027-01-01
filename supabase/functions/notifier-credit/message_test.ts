// deno test supabase/functions/notifier-credit/  (ou : node --test sur ce fichier)
import assert from "node:assert/strict";
import { test } from "node:test";
import { deuxMonnaies, resume, texte } from "./message.ts";

const credit = { boutique: "Boutique A", montant_mru: 12500, saisi_le: "2026-12-23T14:05:09.123+00:00" };

test("montants groupés par trois", () => {
  assert.deepEqual([5, 500, 1234567].map(deuxMonnaies), ["50 MRO (5 MRU)", "5\u202f000 MRO (500 MRU)", "12\u202f345\u202f670 MRO (1\u202f234\u202f567 MRU)"]);
});

test("boutique, montant et date dans les deux langues", () => {
  assert.deepEqual(texte(credit, "fr"), {
    title: "Boutique A",
    body: "Crédit de 125\u202f000 MRO (12\u202f500 MRU) noté à votre nom le 23/12/2026 14:05.",
  });
  const ar = texte(credit, "ar").body;
  assert.ok(ar.includes("125\u202f000 MRO (12\u202f500 MRU)") && ar.includes("23/12/2026 14:05"));
});

test("ce que le client a pris, si c'est écrit", () => {
  const riz = { ...credit, description: " Riz 5 kg,\nhuile " };
  assert.equal(
    texte(riz, "fr").body,
    "Crédit de 125\u202f000 MRO (12\u202f500 MRU) : \u2068Riz 5 kg, huile\u2069\nNoté à votre nom le 23/12/2026 14:05.",
  );
  assert.ok(texte(riz, "ar").body.includes("\u2068Riz 5 kg, huile\u2069\n"));
  for (const description of [null, "", "  "]) {
    assert.deepEqual(texte({ ...credit, description }, "fr"), texte(credit, "fr"));
  }
});

test("un long détail est coupé", () => {
  assert.equal(resume("é".repeat(120)), "é".repeat(120));
  assert.equal(resume("🍚".repeat(200)), "🍚".repeat(119) + "…");
});
