# Keliai iOS — правила для агента

Начни с `README.md`. В репозитории лежит **код приложения** и проектные документы (`docs/`).

## Раскладка

- `project.yml` — проект описан для **XcodeGen**; `Keliai.xcodeproj` и `Keliai/Info.plist`
  генерируются (`xcodegen generate`) и в git не лежат. Новые файлы в `Keliai/` и `KeliaiTests/`
  подхватываются сами; настройки сборки и ключи `Info.plist` меняются в `project.yml`.
- `KeliaiKit/` — Swift-пакет без UI (модели API, клиент, даты Вильнюса, правила, PKCE). **Только
  Foundation**: его тесты идут на Linux (`cd KeliaiKit && swift test`), не тяни туда UIKit/SwiftUI.
  Логику, которую можно проверить без телефона, клади сюда.
- `Keliai/` — приложение (SwiftUI): `App/`, `UI/`, `Features/`, `Resources/` (каталог ресурсов).
  `KeliaiTests/` — XCTest, `@testable import Keliai`.
- CI — `.github/workflows/ios.yml`: `swift test` на Linux + сборка и тесты на `xcode-27` (Xcode 27).
  Выпуск — `.github/workflows/testflight.yml` → `fastlane beta` (`fastlane/Fastfile`).

## Правила

- **Платформа**: нативное приложение, Swift + SwiftUI, только iPhone (iPad не цель). Не Expo, не
  React Native, не Capacitor, не WebView-обёртка — так решил пользователь.
- **Сборка только на macOS** с Xcode 26 или новее. На Windows и Linux можно писать код и гонять
  `swift test` в `KeliaiKit`, но приложение там не собирается. **Не утверждай, что код
  компилируется или работает, пока CI не зелёный** (или пока не собрал сам на Mac); не делай вид,
  что проверил то, что не собиралось.
- **Язык**: интерфейс — литовский, тексты брать дословно из веб-версии
  (`../keliai-app/apps/web/src/mobile/*`, `features/field/*`); комментарии в коде — короткие, на
  литовском; общение с пользователем — русский.
- **Контракт API** — `../keliai-app/docs/openapi.json`. Не придумывать поля: если чего-то нет в
  OpenAPI — смотреть код API (`apps/api/src/<модуль>/`). Тела запросов — строго по схеме: сервер
  валидирует Zod `.strict()`, лишнее поле → 400.
- **Время**: «сегодня», неделя, месяц — всегда по `Europe/Vilnius`, не по часовому поясу телефона
  (`docs/05-business-rules.md`).
- **Изменения сервера** делаются в `../keliai-app` по его правилам (`keliai-app/CLAUDE.md`: обновить
  `docs/spec.md`, `docs/architecture.md`, `pnpm check`, интеграционные тесты, `pnpm api:generate`).
  Не коммитить в `keliai-app` без согласия пользователя.
- **Окружения**: разработка и тесты — `https://app-dev.tkeliai.lt` (выдуманные данные).
  `https://app-test.tkeliai.lt` — **пилот с настоящими данными компании**: туда не писать тестовые
  записи.
- **Секреты** (токены сессии) — только Keychain. Никаких ключей API в коде приложения: к Gemini
  ходит сервер, у приложения ключа нет.
- **Репозиторий публичный**: никаких секретов, сертификатов (`.p8`, `.p12`, профили), Team ID,
  имён людей, настоящих данных компании и локальных путей — ни в коде, ни в документах, ни в
  сообщениях коммитов. Секреты выпуска — только в окружении GitHub `testflight`.
- Зависимости — минимум: Apple SDK + (по желанию) `swift-openapi-generator` / `-runtime` /
  `-urlsession`. Каждую новую зависимость — объяснить пользователю.
