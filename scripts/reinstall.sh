#!/bin/zsh
# Еженедельная переустановка Gym на iPhone и часы.
# Бесплатный аккаунт Apple подписывает приложение на 7 дней — этот скрипт пересобирает его
# со свежей подписью и ставит поверх старого (данные сохраняются).
#
#   scripts/reinstall.sh        — только если с прошлого воскресенья 03:00 переустановки ещё не было
#   scripts/reinstall.sh now    — сразу
set -uo pipefail

PROJECT="$HOME/Developer/gym-ios"
PHONE_UDID="00008120-001014DA2204A01E"
STATE_DIR="$HOME/Library/Application Support/gym-reinstall"
STAMP="$STATE_DIR/last-success"
LOG="$HOME/Library/Logs/gym-reinstall.log"
BUILD="$PROJECT/build/release"
PROFILES="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
export PATH="/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin"

mkdir -p "$STATE_DIR"
exec >>"$LOG" 2>&1

notify() { osascript -e "display notification \"$2\" with title \"Gym\" subtitle \"$1\"" >/dev/null 2>&1 || true; }
log() { print -r -- "$(date '+%Y-%m-%d %H:%M:%S') $*"; }

# Момент последнего воскресенья 03:00
dow=$(date +%u)                     # 1 = пн … 7 = вс
back=$(( dow % 7 ))
due_at=$(date -v-"${back}"d -v3H -v0M -v0S +%s)
(( $(date +%s) < due_at )) && due_at=$(( due_at - 7 * 86400 ))
last=$(cat "$STAMP" 2>/dev/null || echo 0)

if [[ "${1:-}" != "now" ]] && (( last >= due_at )); then
  exit 0
fi

log "=== переустановка (последняя успешная: $( (( last > 0 )) && date -r "$last" '+%Y-%m-%d %H:%M' || echo никогда))"

# iPhone должен быть доступен — по Wi‑Fi или кабелю
if ! xcrun devicectl list devices 2>/dev/null | grep "$PHONE_UDID" | grep -qE "available|connected"; then
  log "iPhone недоступен — повторю через час"
  exit 1
fi

# Старые профили наших bundle ID удаляем, чтобы Xcode выпустил новые на 7 дней
for f in "$PROFILES"/*.mobileprovision(N); do
  if security cms -D -i "$f" 2>/dev/null | grep -q "local\.ctyzc\.gym"; then rm -f "$f"; fi
done

cd "$PROJECT" || exit 1
[[ -x /opt/homebrew/bin/xcodegen ]] && xcodegen generate -q

if ! xcodebuild -project Gym.xcodeproj -scheme Gym -configuration Release \
      -destination 'generic/platform=iOS' -derivedDataPath "$BUILD" \
      -allowProvisioningUpdates build > "$STATE_DIR/build.log" 2>&1; then
  tail -20 "$STATE_DIR/build.log"
  log "сборка не удалась (часто это значит, что нужно заново войти в Apple ID в Xcode → Settings → Accounts)"
  notify "Переустановка не удалась" "Не получилось собрать приложение. Подробности в ~/Library/Logs/gym-reinstall.log"
  exit 1
fi

APP="$BUILD/Build/Products/Release-iphoneos/Gym.app"
exp=$(security cms -D -i "$APP/embedded.mobileprovision" 2>/dev/null | plutil -extract ExpirationDate raw - 2>/dev/null)
log "собрано, подпись действует до $exp"

if ! xcrun devicectl device install app --device "$PHONE_UDID" "$APP"; then
  log "установка на iPhone не удалась — повторю через час"
  exit 1
fi
log "установлено на iPhone"

# Часы: ставим напрямую, если видны (иначе iPhone сам обновит приложение на часах)
WATCH_UDID=$(xcrun devicectl list devices 2>/dev/null | awk '/Watch/ && (/available/ || /connected/) && /physical/ {for (i=1;i<=NF;i++) if ($i ~ /^[0-9A-F-]{25,}$/) print $i}' | head -1)
if [[ -n "$WATCH_UDID" ]]; then
  xcrun devicectl device install app --device "$WATCH_UDID" "$APP/Watch/GymWatch.app" && log "установлено на часы" || log "на часы поставить не удалось — обновятся через iPhone"
fi

date +%s > "$STAMP"
notify "Приложение обновлено" "Подпись действует до $exp"
log "готово"
exit 0
