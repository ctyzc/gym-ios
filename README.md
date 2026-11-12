# Gym — iPhone и Apple Watch

Нативная версия трекера https://ctyzc.github.io/gym/. Данные общие с сайтом через секретный Gist.

- `Shared/` — модели и логика (перенос из index.html), связь iPhone ↔ часы
- `iOS/` — приложение для iPhone, синхронизация с Gist
- `Widgets/` — Live Activity и Dynamic Island
- `Watch/` — приложение для часов, HealthKit, кнопка действия
- `Tests/` — тесты логики: `xcodebuild test -scheme Gym -destination 'platform=iOS Simulator,name=iPhone 18 Pro'`

Проект генерируется XcodeGen: `xcodegen generate`.

## Еженедельная переустановка
Бесплатный аккаунт Apple подписывает приложение на 7 дней. Gym вместе с I'Music и PixelPocket
переустанавливает общий скрипт `~/Developer/tools/reinstall/reinstall.sh` (данные сохраняются).
Его запускает LaunchAgent `local.ctyzc.reinstall` — в воскресенье в 03:00, а если не получилось,
то каждый час. Лог — `~/Library/Logs/reinstall.log`.

Вручную: `scripts/reinstall.sh`. Состояние всех приложений: `~/Developer/tools/reinstall/reinstall.sh status`.

Проект лежит в `~/Developer`, а не в «Документах»: фоновым задачам macOS запрещает читать «Документы».
