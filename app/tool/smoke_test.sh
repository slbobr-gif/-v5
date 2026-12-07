#!/usr/bin/env bash
# Дымовой тест: ставит APK на эмулятор, запускает, ждёт и проверяет, что приложение живо.
# Журнал падения и снимок экрана — в отчёт сборки (GITHUB_STEP_SUMMARY) и в артефакт smoke-test.
set -u
APK="$1"
PREVIOUS_APK="${2:-}"
PKG=ru.putnik.app
OUT="smoke/clean"
if [ -f "$PREVIOUS_APK" ]; then
  bash "$0" "$APK" || exit 1
  adb uninstall "$PKG" || exit 1
  OUT="smoke/upgrade"
fi
mkdir -p "$OUT"
summary() { echo "$1" >> "${GITHUB_STEP_SUMMARY:-/dev/stdout}"; }

install() {
  local apk="$1"
  if ! adb install -r "$apk" >> "$OUT/install.txt" 2>&1; then
    summary "## ❌ APK не установился"
    summary '```'; summary "$(cat "$OUT/install.txt")"; summary '```'
    exit 1
  fi
}

adb wait-for-device
adb shell settings put global window_animation_scale 0 || true
# Seed an installation of the previous release, then exercise a real package update.
if [ -f "$PREVIOUS_APK" ]; then
  install "$PREVIOUS_APK"
  adb shell am start -W -n "$PKG/.LaunchActivity" > "$OUT/previous-start.txt" 2>&1
  adb shell am force-stop "$PKG"
fi
install "$APK"

adb logcat -c
adb shell am start -W -n "$PKG/.LaunchActivity" > "$OUT/start.txt" 2>&1
READY=0
for attempt in $(seq 1 45); do
  if adb logcat -d -s Putnik:I | grep -q 'Application UI ready'; then
    READY=1
    break
  fi
  sleep 1
done
# Catch failures shortly after the game or onboarding became available.
sleep 5
adb exec-out screencap -p > "$OUT/screen.png" || true
PID="$(adb shell pidof "$PKG" | tr -d '\r')"
adb logcat -d > "$OUT/logcat.txt"
FOCUS="$(adb shell dumpsys window | grep -E 'mCurrentFocus|mFocusedApp' | head -2 | tr -d '\r')"

# Выжимка: падения Java/Kotlin, нативные падения, ошибки Flutter
grep -n -A 45 -E "FATAL EXCEPTION|Fatal signal|E flutter|E/flutter|AndroidRuntime" "$OUT/logcat.txt" | head -200 > "$OUT/crash.txt" || true

if [ -z "$PID" ] || [ "$READY" -ne 1 ]; then
  summary "## ❌ Приложение упало при запуске на эмуляторе (Android 14)"
  summary "Скопируй блок ниже и пришли разработчику."
  summary '```'; summary "$(head -150 "$OUT/crash.txt")"; summary '```'
  summary "Окно: $FOCUS"
  exit 1
fi

# Вторая проверка: приложение не только живо, но и показывает экран Flutter
if ! printf "%s\n" "$FOCUS" | grep -q "$PKG.*MainActivity"; then
  summary "## ❌ Flutter MainActivity не на переднем плане: $FOCUS"
  exit 1
fi
summary "## ✅ Путник загрузил игровой экран или онбординг"
summary "Процесс: $PID · окно: $FOCUS"
if [ -s "$OUT/crash.txt" ]; then
  summary "### Предупреждения в журнале"
  summary '```'; summary "$(head -60 "$OUT/crash.txt")"; summary '```'
fi
exit 0
