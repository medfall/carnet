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

# Nom affiché sous l'icône du téléphone.
sed -i.bak 's/android:label="carnet_credit"/android:label="Carnet"/' "$manifest" && rm -f "$manifest.bak"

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

echo "--- Permissions du manifeste :"
grep -n "uses-permission" "$manifest" || true

# flutter create ajoute un test d'exemple qui ne correspond pas à l'appli.
rm -f test/widget_test.dart

flutter pub get
echo "Prêt. Lancez : flutter run --dart-define-from-file=env.json"
