#!/usr/bin/env bash
# Prépare le projet la première fois : génère les dossiers Android/iOS
# (sans toucher au code de lib/) et télécharge les paquets.
set -euo pipefail
cd "$(dirname "$0")"

flutter create . --project-name carnet_credit --org mr.carnetcredit --platforms=android,ios

# Android : autoriser Internet aussi en version finale (release).
manifest=android/app/src/main/AndroidManifest.xml
if ! grep -q '<uses-permission android:name="android.permission.INTERNET"' "$manifest"; then
  python3 - "$manifest" <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
s = s.replace("<application", '<uses-permission android:name="android.permission.INTERNET"/>\n    <application', 1)
# Android 11+ : déclarer l'ouverture de liens https (rappels WhatsApp via wa.me).
s = s.replace("</manifest>", '    <queries>\n        <intent>\n            <action android:name="android.intent.action.VIEW"/>\n            <data android:scheme="https"/>\n        </intent>\n    </queries>\n</manifest>', 1)
open(p, "w", encoding="utf-8").write(s)
PY
fi
# Rappels au boutiquier (notifications locales planifiées) :
# redémarrage du téléphone + récepteurs du plugin flutter_local_notifications.
if ! grep -q 'ScheduledNotificationReceiver' "$manifest"; then
  python3 - "$manifest" <<'PY2'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
s = s.replace("<application", '<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>\n    <application', 1)
recepteurs = """        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON" />
            </intent-filter>
        </receiver>
    </application>"""
s = s.replace("    </application>", recepteurs, 1)
open(p, "w", encoding="utf-8").write(s)
PY2
fi

# Notifications au client (Firebase) : inscription par identifiant d'installation,
# et seulement une fois connecté (jamais au simple démarrage de l'appli).
if ! grep -q 'firebase_messaging_installation_id_enabled' "$manifest"; then
  python3 - "$manifest" <<'PY2'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
reglages = """        <meta-data android:name="firebase_messaging_installation_id_enabled" android:value="true" />
        <meta-data android:name="com.google.firebase.messaging.default_notification_icon" android:resource="@drawable/ic_notification" />
        <meta-data android:name="firebase_messaging_auto_init_enabled" android:value="false" />
        <meta-data android:name="firebase_analytics_collection_enabled" android:value="false" />
    </application>"""
s = s.replace("    </application>", reglages, 1)
open(p, "w", encoding="utf-8").write(s)
PY2
fi

# Dictée de « Reprendre mon cahier » : micro, et accès au service vocal du téléphone.
# Le micro reste facultatif : sans lui, l'appli s'installe et on tape au clavier.
if ! grep -q 'android.permission.RECORD_AUDIO' "$manifest"; then
  python3 - "$manifest" <<'PY2'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
s = s.replace("<application", '<uses-permission android:name="android.permission.RECORD_AUDIO"/>\n    <uses-feature android:name="android.hardware.microphone" android:required="false"/>\n    <application', 1)
s = s.replace("</manifest>", '    <queries>\n        <intent>\n            <action android:name="android.speech.RecognitionService"/>\n        </intent>\n    </queries>\n</manifest>', 1)
open(p, "w", encoding="utf-8").write(s)
PY2
fi

# flutter_local_notifications demande le « desugaring » Java côté Android.
gradle=android/app/build.gradle.kts
if ! grep -q 'isCoreLibraryDesugaringEnabled' "$gradle"; then
  python3 - "$gradle" <<'PY2'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
s = s.replace("    compileOptions {", "    compileOptions {\n        isCoreLibraryDesugaringEnabled = true", 1)
# flutter_local_notifications et androidx.core 1.19 se compilent avec Android 37.
s = s.replace("compileSdk = flutter.compileSdkVersion", "compileSdk = maxOf(flutter.compileSdkVersion, 37)", 1)
s += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
open(p, "w", encoding="utf-8").write(s)
PY2
fi

# Identifiant Google Play de l'appli : com.mr.carnet (choisi dans la Play Console,
# définitif après le premier envoi). Le code Kotlin garde son espace de noms d'origine.
python3 - "$gradle" <<'PYID'
import re, sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
s2 = re.sub(r'applicationId = "[^"]*"', 'applicationId = "com.mr.carnet"', s, count=1)
if 'applicationId = "com.mr.carnet"' not in s2:
    raise SystemExit("build.gradle.kts : applicationId introuvable, le régler à la main sur com.mr.carnet.")
open(p, "w", encoding="utf-8").write(s2)
PYID

# Nom affiché sous l'icône du téléphone.
sed -i.bak 's/android:label="carnet_credit"/android:label="Carnet"/' "$manifest" && rm -f "$manifest.bak"

# Icône Carnet (à la place du logo Flutter) et icône des notifications.
cp -R android-modeles/. android/app/src/main/res/

# Signature « release » pour Google Play : lit android/key.properties
# (jamais dans git). Sans ce fichier, la version release reste signée avec la clé de debug.
if ! grep -q 'keystoreProperties' "$gradle"; then
  python3 - "$gradle" <<'PY3'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
s = "import java.io.FileInputStream\nimport java.util.Properties\n\n" + s
charge = """
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {"""
s = s.replace("\nandroid {", charge, 1)
configs = """    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String?
            keyPassword = keystoreProperties["keyPassword"] as String?
            storeFile = keystoreProperties["storeFile"]?.let { file(it) }
            storePassword = keystoreProperties["storePassword"] as String?
        }
    }

    buildTypes {"""
s = s.replace("    buildTypes {", configs, 1)
s = s.replace('signingConfig = signingConfigs.getByName("debug")',
              'signingConfig = signingConfigs.getByName(if (keystorePropertiesFile.exists()) "release" else "debug")', 1)
open(p, "w", encoding="utf-8").write(s)
PY3
fi

# iPhone : nom affiché, langues, notifications, iPhone seulement et icône Carnet.
if [ -d ios/Runner ]; then
  python3 - <<'PY4'
import json, pathlib, plistlib, shutil

runner = pathlib.Path("ios/Runner")

plist = runner / "Info.plist"
infos = plistlib.loads(plist.read_bytes())
infos["CFBundleDisplayName"] = "Carnet"
infos["CFBundleDevelopmentRegion"] = "fr"
infos["CFBundleLocalizations"] = ["fr", "ar"]
# Dictée de « Reprendre mon cahier » (sans ces textes, iOS ferme l'appli).
infos["NSMicrophoneUsageDescription"] = "Pour dicter le nom et le total dû de vos clients."
infos["NSSpeechRecognitionUsageDescription"] = "Pour écrire à votre place ce que vous dictez."
plist.write_bytes(plistlib.dumps(infos, sort_keys=False))

# Demandé par flutter_local_notifications : recevoir le toucher sur le rappel.
delegue = runner / "AppDelegate.swift"
s = delegue.read_text(encoding="utf-8")
if "UNUserNotificationCenter" not in s:
    retour = "    return super.application(application, didFinishLaunchingWithOptions: launchOptions)"
    if retour not in s:
        raise SystemExit("AppDelegate.swift a changé : ajouter le délégué des notifications à la main.")
    s = s.replace(retour, "    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate\n" + retour, 1)
    delegue.write_text(s, encoding="utf-8")

# iPhone seulement (sinon l'App Store demande aussi des captures d'iPad).
projet = pathlib.Path("ios/Runner.xcodeproj/project.pbxproj")
s = projet.read_text(encoding="utf-8")
projet.write_text(s.replace('TARGETED_DEVICE_FAMILY = "1,2"', 'TARGETED_DEVICE_FAMILY = 1'), encoding="utf-8")

# Une seule image de 1024 px : Xcode fabrique les autres tailles.
icones = runner / "Assets.xcassets/AppIcon.appiconset"
for f in icones.glob("*.png"):
    f.unlink()
shutil.copy("ios-modeles/icone-1024.png", icones / "icone-1024.png")
(icones / "Contents.json").write_text(json.dumps({
    "images": [{"filename": "icone-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
    "info": {"author": "xcode", "version": 1},
}, indent=2))
PY4
fi

echo "--- Permissions du manifeste :"
grep -n "uses-permission" "$manifest" || true

# flutter create ajoute un test d'exemple qui ne correspond pas à l'appli.
rm -f test/widget_test.dart

flutter pub get
echo "Prêt. Lancez : flutter run --dart-define-from-file=env.json"
