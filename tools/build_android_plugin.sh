#!/usr/bin/env bash
# Reconstruit l'AAR du updater Android sans Gradle : JDK + android.jar suffisent.
set -euo pipefail
cd "$(dirname "$0")/.."

GODOT_VERSION="4.7.2.stable"
GODOT_AAR_URL="https://repo1.maven.org/maven2/org/godotengine/godot/${GODOT_VERSION}/godot-${GODOT_VERSION}.aar"
CACHE_DIR="tools/downloads"
GODOT_AAR="${CACHE_DIR}/godot-${GODOT_VERSION}.aar"
STAGE="build/android-updater"
CLASSES="${STAGE}/classes"
AAR_OUT="addons/neon_leap_updater/bin/NeonLeapUpdater.aar"

JDK_HOME="${JAVA_HOME:-${PWD}/tools/jdk}"
ANDROID_HOME="${ANDROID_HOME:-${PWD}/tools/android-sdk}"

if [ -x "${JDK_HOME}/bin/javac" ]; then
  JAVAC="${JDK_HOME}/bin/javac"
  JAR="${JDK_HOME}/bin/jar"
else
  JAVAC="$(command -v javac)"
  JAR="$(command -v jar)"
fi

ANDROID_JAR=""
for api in 36 35 34; do
  if [ -f "${ANDROID_HOME}/platforms/android-${api}/android.jar" ]; then
    ANDROID_JAR="${ANDROID_HOME}/platforms/android-${api}/android.jar"
    break
  fi
done
if [ -z "${ANDROID_JAR}" ]; then
  echo "android.jar introuvable : installez platforms;android-35 (ou 36) dans ${ANDROID_HOME}" >&2
  exit 1
fi

mkdir -p "${CACHE_DIR}" "${STAGE}" "${CLASSES}" "$(dirname "${AAR_OUT}")"
if [ ! -f "${GODOT_AAR}" ]; then
  echo "Téléchargement de la Godot Android library ${GODOT_VERSION}…"
  curl -fL --retry 3 -o "${GODOT_AAR}" "${GODOT_AAR_URL}"
fi

rm -rf "${CLASSES:?}"/*
unzip -p "${GODOT_AAR}" classes.jar > "${STAGE}/godot-classes.jar"

"${JAVAC}" -encoding UTF-8 -source 17 -target 17 -Xlint:-options \
  -classpath "${ANDROID_JAR}:${STAGE}/godot-classes.jar" \
  -d "${CLASSES}" \
  $(find android/updater-plugin/src/main/java -name '*.java')

rm -rf "${STAGE}/aar"
mkdir -p "${STAGE}/aar"
cp android/updater-plugin/src/main/AndroidManifest.xml "${STAGE}/aar/"
"${JAR}" --create --file "${STAGE}/classes.jar" -C "${CLASSES}" .
cp "${STAGE}/classes.jar" "${STAGE}/aar/classes.jar"
AAR_ABS="${PWD}/${AAR_OUT}"
( cd "${STAGE}/aar" && "${JAR}" --create --file "${AAR_ABS}" . )

echo "AAR prêt : ${AAR_OUT} ($(du -h "${AAR_OUT}" | cut -f1))"
