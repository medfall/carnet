"""Dépose les captures dans le brouillon de la fiche App Store et recopie le contact
déjà saisi dans TestFlight. N'affiche jamais de donnée personnelle (journal public).
N'envoie rien en vérification et ne touche pas au compte de test."""
import glob, hashlib, os, sys, time
import jwt, requests

APP = "6854104870"
API = "https://api.appstoreconnect.apple.com/v1"


def entetes():
    n = int(time.time())
    t = jwt.encode({"iss": os.environ["ISSUER_ID"], "iat": n, "exp": n + 600, "aud": "appstoreconnect-v1"},
                   os.environ["KEY_P8"], algorithm="ES256", headers={"kid": os.environ["KEY_ID"]})
    return {"Authorization": "Bearer " + t}


def api(m, chemin, corps=None):
    r = requests.request(m, API + chemin, headers=entetes(), json=corps, timeout=60)
    if r.status_code >= 400:
        try:
            codes = [e.get("code") for e in r.json().get("errors", [])]
        except ValueError:
            codes = []
        sys.exit(f"{m} {chemin.split('?')[0]} : {r.status_code} {codes}")
    return r.json() if r.content else {}


versions = api("GET", f"/apps/{APP}/appStoreVersions?filter[platform]=IOS")["data"]
v = [x for x in versions if x["attributes"]["appStoreState"] == "PREPARE_FOR_SUBMISSION"]
if len(v) != 1:
    sys.exit("brouillon introuvable")
v = v[0]["id"]

for loc in api("GET", f"/appStoreVersions/{v}/appStoreVersionLocalizations")["data"]:
    langue = loc["attributes"]["locale"][:2]
    sets = api("GET", f"/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets")["data"]
    s = next((x["id"] for x in sets if x["attributes"]["screenshotDisplayType"] == "APP_IPHONE_61"), None)
    if s is None:
        s = api("POST", "/appScreenshotSets", {"data": {
            "type": "appScreenshotSets", "attributes": {"screenshotDisplayType": "APP_IPHONE_61"},
            "relationships": {"appStoreVersionLocalization": {"data": {
                "type": "appStoreVersionLocalizations", "id": loc["id"]}}}}})["data"]["id"]
    if api("GET", f"/appScreenshotSets/{s}/appScreenshots")["data"]:
        print(langue, ": captures déjà présentes, rien changé")
        continue
    for f in sorted(glob.glob(f"logo/app-store/{langue}-*.png")):
        o = open(f, "rb").read()
        c = api("POST", "/appScreenshots", {"data": {
            "type": "appScreenshots", "attributes": {"fileName": os.path.basename(f), "fileSize": len(o)},
            "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": s}}}}})["data"]
        for op in c["attributes"]["uploadOperations"]:
            r = requests.request(op["method"], op["url"], data=o[op["offset"]:op["offset"] + op["length"]],
                                 headers={h["name"]: h["value"] for h in op["requestHeaders"]}, timeout=120)
            if r.status_code >= 400:
                sys.exit(f"envoi de {os.path.basename(f)} : {r.status_code}")
        api("PATCH", f"/appScreenshots/{c['id']}", {"data": {
            "type": "appScreenshots", "id": c["id"],
            "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(o).hexdigest()}}})
    etats = []
    for _ in range(20):
        time.sleep(5)
        etats = [x["attributes"]["assetDeliveryState"]["state"]
                 for x in api("GET", f"/appScreenshotSets/{s}/appScreenshots")["data"]]
        if all(e in ("COMPLETE", "FAILED") for e in etats):
            break
    print(langue, etats)

champs = ("contactFirstName", "contactLastName", "contactPhone", "contactEmail")
beta = api("GET", f"/apps/{APP}/betaAppReviewDetail")["data"]["attributes"]
contact = {k: beta.get(k) for k in champs}
if not all(contact.values()):
    sys.exit("contact TestFlight incomplet")
d = api("GET", f"/appStoreVersions/{v}/appStoreReviewDetail")["data"]
if all(d["attributes"].get(k) for k in champs):
    print("contact : déjà rempli")
else:
    api("PATCH", f"/appStoreReviewDetails/{d['id']}", {"data": {
        "type": "appStoreReviewDetails", "id": d["id"], "attributes": contact}})
    print("contact : recopié")
