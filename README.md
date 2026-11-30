# Neon Leap

Runner-jumper 3D néon en portrait, fait avec Godot 4.7 pour Android.

## Jouer

L'APK est publié automatiquement dans les [releases GitHub](../../releases) à chaque tag `v*`.

## Commandes

- `./run.sh` — lance le jeu en fenêtré.
- `./test.sh` — smoke test headless (52 vérifications).

Le binaire Godot est cherché dans `tools/godot`, puis dans `../aube-fracturee/tools/godot`. On peut aussi le fournir via `GODOT=/chemin/vers/godot`.

## Build Android local

Prérequis : JDK 17, SDK Android (`platform-tools`, `build-tools;35.0.0`, `platforms;android-35`) et les templates d'export Godot 4.7.2.

```bash
export JAVA_HOME="$PWD/tools/jdk"
export ANDROID_HOME="$PWD/tools/android-sdk"
mkdir -p build
tools/godot --headless --path . --export-release "Android" build/NeonLeap-0.1.0.apk
```

La CI `.github/workflows/android-release.yml` construit l'APK, lance les tests et attache l'APK à la release GitHub lors d'un push de tag :

```bash
git tag v0.1.0
git push origin v0.1.0
```
