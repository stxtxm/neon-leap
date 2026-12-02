# Shorebreak Surfers

Runner de surf cartoon au couchant en portrait, fait avec Godot 4.7 pour
Android, au style crayon pastel. Vue 2D de profil sur une houle qui voyage et
défile aléatoirement vers la gauche ou la droite à chaque secteur. Aucun
obstacle : le jeu est 100 % tricks — tap = saut, glissé = grind, maintien =
pump, swipes = figures (grab, slam, 180/360/720), double-doigt = ROC. Les
tricks enchaînés remplissent un combo de style, la jauge de flow déclenche
le boost max et les coquillages/bonus parsèment la vague.

## Jouer

L'APK est publié automatiquement dans les [releases GitHub](../../releases) à chaque tag `v*`.
Au lancement, l'application vérifie la dernière release : un bandeau
« INSTALLER vX.Y.Z » apparaît sur l'écran titre, télécharge l'APK, vérifie son
empreinte SHA-256 puis ouvre l'installateur Android. La première fois, Android
demande d'autoriser les installations depuis Shorebreak Surfers.

## Commandes

- `./run.sh` — lance le jeu en fenêtré.
- `./test.sh` — smoke test headless.
- `./tools/build_android_plugin.sh` — reconstruit l'AAR du updater Android.

Le binaire Godot est cherché dans `tools/godot`, puis dans `../aube-fracturee/tools/godot`. On peut aussi le fournir via `GODOT=/chemin/vers/godot`.

## Build Android local

Prérequis : JDK 17, SDK Android (`platform-tools`, `build-tools;36.1.0`,
`platforms;android-36`) et les templates d'export Godot 4.7.2.

L'export utilise Gradle à cause du plugin Android du updater. Le build template
doit être installé une fois ; l'AAR est versionné, mais
`./tools/build_android_plugin.sh` le régénère après toute modification du code
Java.

```bash
export JAVA_HOME="$PWD/tools/jdk"
export ANDROID_HOME="$PWD/tools/android-sdk"
./tools/build_android_plugin.sh
mkdir -p build
tools/godot --headless --path . --install-android-build-template \
  --export-release "Android" build/ShorebreakSurfers-0.1.0.apk
```

`version/code` doit augmenter à chaque release pour qu'Android accepte
l'installation par-dessus l'ancienne version. La CI le calcule depuis le tag
(`v1.2.3` → code `10203`) et met aussi à jour `application/config/version`.

L'export ne cible que `arm64-v8a` et compresse les bibliothèques natives
(`gradle_build/compress_native_libraries=true`) : l'APK passe de ~152 Mo à
~28 Mo, sans modifier les ressources du jeu. Réactiver
`architectures/armeabi-v7a` uniquement si un appareil 32 bits doit être supporté.

La CI `.github/workflows/android-release.yml` construit l'APK, lance les tests et
l'attache à la release GitHub lors d'un push de tag :

```bash
git tag v0.2.0
git push origin v0.2.0
```

Godot, le modèle de build Android et les dépendances Gradle sont mis en cache
d'un run à l'autre ; seul `android_source.zip` est extrait de l'archive de
templates (1,1 Go). L'artefact APK n'est pas renvoyé en plus de la release sur
un tag.

## Mise à jour in-app

- `scripts/updater.gd` interroge `releases/latest`, compare les versions,
  télécharge l'APK dans `user://updates` et vérifie le `digest` SHA-256 fourni par
  GitHub.
- `android/updater-plugin` contient le plugin Godot Android : permission
  `REQUEST_INSTALL_PACKAGES`, provider `content://` en lecture seule et ouverture
  de l'installateur système.
- `addons/neon_leap_updater` expose l'AAR à l'export Godot.
