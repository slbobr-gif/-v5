#!/usr/bin/env bash
# Дымовой тест: ставит APK на эмулятор, запускает, ждёт и проверяет, что приложение живо.
# Журнал падения и снимок экрана — в отчёт сборки (GITHUB_STEP_SUMMARY) и в артефакт smoke-test.
set -u
APK="$1"
OUT="smoke"
mkdir -p "$OUT"
PKG=ru.putnik.app
summary() { echo "$1" >> "${GITHUB_STEP_SUMMARY:-/dev/stdout}"; }

adb wait-for-device
# Provenance for independent acceptance: checkout, exact APK and actual device.
{
  printf "checkout_sha=%s\n" "$(git rev-parse HEAD)"
  printf "github_sha=%s\n" "${GITHUB_SHA:-unknown}"
  printf "run_id=%s\n" "${GITHUB_RUN_ID:-local}"
  printf "scenario=production_apk_prologue_rules_profile\n"
  sha256sum "$APK"
  adb shell getprop ro.build.version.release
  adb shell getprop ro.build.version.sdk
  adb shell getprop ro.product.model
  adb shell wm size
  adb shell wm density
} > "$OUT/provenance.txt" 2>&1
# GitHub PR runs build the synthetic merge commit, not necessarily the branch tip.
# Validate the actual checkout against the event and both merge parents.
if [ -n "${GITHUB_ACTIONS:-}" ]; then
  checkout="$(git rev-parse HEAD)"
  if [ "$checkout" != "${GITHUB_SHA:-}" ]; then
    summary "## ❌ Checkout SHA differs from workflow SHA"
    exit 1
  fi
  if [ "${GITHUB_EVENT_NAME:-}" = pull_request ]; then
    if ! python3 - "$GITHUB_EVENT_PATH" "$checkout" >> "$OUT/provenance.txt" <<'PY'
import json, subprocess, sys
with open(sys.argv[1], encoding="utf-8") as f:
    pr = json.load(f)["pull_request"]
head, base = pr["head"]["sha"], pr["base"]["sha"]
parents = subprocess.check_output(
    ["git", "cat-file", "-p", sys.argv[2]], text=True
).split("\n\n", 1)[0].splitlines()
parents = [line.split()[1] for line in parents if line.startswith("parent ")]
print("pr_head_sha=" + head)
print("pr_base_sha=" + base)
print("merge_parents=" + ",".join(parents))
if parents != [base, head]:
    raise SystemExit("Unexpected PR merge parents")
PY
    then
      summary "## ❌ PR merge provenance mismatch"
      exit 1
    fi
  fi
fi
adb shell settings put global window_animation_scale 0 || true
adb install -r "$APK" > "$OUT/install.txt" 2>&1
INSTALL_RC=$?
cat "$OUT/install.txt"
if [ $INSTALL_RC -ne 0 ]; then
  summary "## ❌ APK не установился"
  summary '```'; summary "$(cat "$OUT/install.txt")"; summary '```'
  exit 1
fi

adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 > /dev/null 2>&1
sleep 30
if ! adb exec-out screencap -p > "$OUT/screen.png" || [ ! -s "$OUT/screen.png" ]; then
  summary "## ❌ Не получен снимок Android"
  exit 1
fi
# UI hierarchy helps locate real onboarding controls for subsequent scenario automation.
# Some Flutter views expose limited semantics; absence is diagnostic, not acceptance.
adb shell uiautomator dump /sdcard/putnik-smoke.xml > "$OUT/ui-dump.txt" 2>&1 && adb pull /sdcard/putnik-smoke.xml "$OUT/ui.xml" >> "$OUT/ui-dump.txt" 2>&1 || true
adb shell dumpsys package "$PKG" | grep -E "versionCode=|versionName=" > "$OUT/package-version.txt" || true
PID="$(adb shell pidof "$PKG" | tr -d '\r')"
adb logcat -d > "$OUT/logcat.txt"
FOCUS="$(adb shell dumpsys window | grep -E 'mCurrentFocus|mFocusedApp' | head -2 | tr -d '\r')"

# Выжимка: падения Java/Kotlin, нативные падения, ошибки Flutter
grep -n -A 45 -E "FATAL EXCEPTION|Fatal signal|E flutter|E/flutter|AndroidRuntime" "$OUT/logcat.txt" | head -200 > "$OUT/crash.txt" || true

if [ -z "$PID" ] || grep -q "FATAL EXCEPTION\|Fatal signal" "$OUT/logcat.txt"; then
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
summary "## ✅ Приложение запустилось и работает 30 секунд"
summary "Процесс: $PID · окно: $FOCUS"
if [ -s "$OUT/crash.txt" ]; then
  summary "### Предупреждения в журнале"
  summary '```'; summary "$(head -60 "$OUT/crash.txt")"; summary '```'
fi

# Exercise the actual installed APK, not a Flutter/Linux fixture.
# Each page must expose its expected counter and a unique enabled Next control.
for page in 1 2 3 4 5; do
  adb shell uiautomator dump /sdcard/putnik-page.xml > "$OUT/prologue-$page-dump.txt" 2>&1 || exit 1
  adb pull /sdcard/putnik-page.xml "$OUT/prologue-$page.xml" >> "$OUT/prologue-$page-dump.txt" 2>&1 || exit 1
  if ! coords="$(python3 - "$OUT/prologue-$page.xml" "$page" <<'PY'
import re, sys, xml.etree.ElementTree as ET
nodes = list(ET.parse(sys.argv[1]).iter("node"))
def labels(n):
    return [n.get("text", ""), n.get("content-desc", "")]
counter = f"{sys.argv[2]} / 5"
if not any(counter in labels(n) for n in nodes):
    raise SystemExit(f"Missing prologue counter: {counter}")
buttons = [n for n in nodes if "Дальше" in labels(n)
           and n.get("enabled") == "true" and n.get("clickable") == "true"]
if len(buttons) != 1:
    raise SystemExit(f"Expected one enabled Next button, found {len(buttons)}")
x1, y1, x2, y2 = map(int, re.findall(r"\d+", buttons[0].get("bounds", "")))
if x2 <= x1 or y2 <= y1:
    raise SystemExit("Empty Next bounds")
print((x1+x2)//2, (y1+y2)//2)
PY
)"; then
    summary "## ❌ Не подтверждена страница пролога $page"
    exit 1
  fi
  adb exec-out screencap -p > "$OUT/prologue-$page.png" || exit 1
  [ -s "$OUT/prologue-$page.png" ] || exit 1
  read -r x y <<< "$coords"
  adb shell input tap "$x" "$y" || exit 1
  sleep 2
done
summary "## ✅ Проверены пять страниц пролога на установленном APK"

# Continue through the six real rules slides, then verify arrival at profile.
for page in 1 2 3 4 5 6; do
  adb shell uiautomator dump /sdcard/putnik-rules.xml > "$OUT/rules-$page-dump.txt" 2>&1 || exit 1
  adb pull /sdcard/putnik-rules.xml "$OUT/rules-$page.xml" >> "$OUT/rules-$page-dump.txt" 2>&1 || exit 1
  if ! coords="$(python3 - "$OUT/rules-$page.xml" "$page" <<'PY'
import re, sys, xml.etree.ElementTree as ET
nodes = list(ET.parse(sys.argv[1]).iter("node"))
page = int(sys.argv[2])
def labels(n):
    return [n.get("text", ""), n.get("content-desc", "")]
counter = f"Слайд {page} из 6"
if not any(counter in label.splitlines() for n in nodes for label in labels(n)):
    raise SystemExit(f"Missing rules counter: {counter}")
target = "Собраться в путь" if page == 6 else "Дальше"
buttons = [n for n in nodes if target in labels(n)
           and n.get("enabled") == "true" and n.get("clickable") == "true"]
if len(buttons) != 1:
    raise SystemExit(f"Expected one enabled {target}, found {len(buttons)}")
x1, y1, x2, y2 = map(int, re.findall(r"\d+", buttons[0].get("bounds", "")))
if x2 <= x1 or y2 <= y1:
    raise SystemExit("Empty button bounds")
print((x1+x2)//2, (y1+y2)//2)
PY
)"; then
    summary "## ❌ Не подтверждён слайд правил $page"
    exit 1
  fi
  adb exec-out screencap -p > "$OUT/rules-$page.png" || exit 1
  [ -s "$OUT/rules-$page.png" ] || exit 1
  read -r x y <<< "$coords"
  adb shell input tap "$x" "$y" || exit 1
  sleep 2
done
adb shell uiautomator dump /sdcard/putnik-profile.xml > "$OUT/profile-dump.txt" 2>&1 || exit 1
adb pull /sdcard/putnik-profile.xml "$OUT/profile.xml" >> "$OUT/profile-dump.txt" 2>&1 || exit 1
python3 - "$OUT/profile.xml" <<'PY' || exit 1
import sys, xml.etree.ElementTree as ET
assert any("Как тебя зовут?" in (n.get("text"), n.get("content-desc"))
           for n in ET.parse(sys.argv[1]).iter("node")), "Profile screen not reached"
PY
adb exec-out screencap -p > "$OUT/profile.png" || exit 1
[ -s "$OUT/profile.png" ] || exit 1
adb logcat -d > "$OUT/logcat-after-onboarding.txt" || exit 1
if grep -q "FATAL EXCEPTION\|Fatal signal" "$OUT/logcat-after-onboarding.txt" || [ -z "$(adb shell pidof "$PKG")" ]; then
  summary "## ❌ Crash during onboarding"
  exit 1
fi
summary "## ✅ Проверены шесть слайдов правил и переход к профилю"

exit 0
