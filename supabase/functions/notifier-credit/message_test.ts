// deno test supabase/functions/notifier-credit/  (ou : node --test sur ce fichier)
import assert from "node:assert/strict";
import { test } from "node:test";
import { mru, texte } from "./message.ts";

const credit = { boutique: "Boutique A", montant_mru: 12500, saisi_le: "2026-12-23T14:05:09.123+00:00" };

test("montants groupés par trois", () => {
  assert.deepEqual([5, 500, 1000, 1234567].map(mru), ["5 MRU", "500 MRU", "1\u202f000 MRU", "1\u202f234\u202f567 MRU"]);
});

test("boutique, montant et date dans les deux langues", () => {
  assert.deepEqual(texte(credit, "fr"), {
    title: "Boutique A",
    body: "Crédit de 12\u202f500 MRU noté à votre nom le 23/12/2026 14:05.",
  });
  const ar = texte(credit, "ar").body;
  assert.ok(ar.includes("12\u202f500 MRU") && ar.includes("23/12/2026 14:05"));
});
