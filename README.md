# Gym — iPhone и Apple Watch

Нативная версия трекера https://ctyzc.github.io/gym/. Данные общие с сайтом через секретный Gist.

- `Shared/` — модели и логика (перенос из index.html), связь iPhone ↔ часы
- `iOS/` — приложение для iPhone, синхронизация с Gist
- `Widgets/` — Live Activity и Dynamic Island
- `Watch/` — приложение для часов, HealthKit, кнопка действия
- `Tests/` — тесты логики: `xcodebuild test -scheme Gym -destination 'platform=iOS Simulator,name=iPhone 18 Pro'`

Проект генерируется XcodeGen: `xcodegen generate`.

## Еженедельная переустановка
Бесплатный аккаунт Apple подписывает приложение на 7 дней. `scripts/reinstall.sh` пересобирает его
со свежей подписью и ставит на iPhone (данные сохраняются). LaunchAgent
`~/Library/LaunchAgents/com.ctyzc.gym.reinstall.plist` запускает его в воскресенье в 03:00 и,
если не получилось, повторяет каждый час. Лог — `~/Library/Logs/gym-reinstall.log`.

Вручную: `scripts/reinstall.sh now`. Отключить: `launchctl bootout gui/$(id -u)/com.ctyzc.gym.reinstall`.

Проект лежит в `~/Developer`, а не в «Документах»: фоновым задачам macOS запрещает читать «Документы».
