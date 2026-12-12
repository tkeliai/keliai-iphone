# Keliai — приложение для iPhone

Нативный клиент системы учёта дорожных работ «Keliai» для iPhone: то, что мастер делает на объекте
с телефона — **люди и часы**, **работы за день**, **часы техники**. Приложение повторяет телефонную
веб-версию системы (`https://<сервер>/m`), а не офисную.

**Статус: MVP.** Есть вход, выбор объекта и дня, люди и часы, работы, техника. Журнал объекта с
фото, голосовой ввод и уведомления — следующие этапы (`docs/08-plan-and-questions.md`).

## Решения

- **Нативное приложение на Swift + SwiftUI**, только iPhone (iOS 17+). Не Expo / React Native, не
  обёртка WebView.
- **Вход через сервер**: приложение открывает страницу входа системы (Microsoft Entra ID) в
  `ASWebAuthenticationSession`, сервер возвращает одноразовый код на `keliai://auth`, приложение
  меняет его (PKCE) на токен сессии и шлёт его в заголовке `X-Keliai-Session`. Токен хранится только
  в Keychain. Серверная часть этого входа уже работает (`docs/06-backend-changes.md` — описание).
- **Интерфейс — на литовском**, тексты взяты дословно из веб-версии. Документы — на русском.
- Время («сегодня», неделя, месяц) — всегда по `Europe/Vilnius`.
- Сторонних зависимостей нет: только Apple SDK.

## Структура

```
project.yml            описание проекта для XcodeGen (Keliai.xcodeproj и Info.plist в git не лежат)
Signing.xcconfig       подпись; свой Team ID — в Signing.local.xcconfig (в git не попадает)
KeliaiKit/             Swift-пакет без UI: модели API, клиент, даты Вильнюса, правила, PKCE
                       (только Foundation — тесты идут и на Linux)
Keliai/                приложение: App/ (состояние, сервер, Keychain), UI/, Features/, Resources/
KeliaiTests/           модульные тесты приложения (XCTest)
fastlane/Fastfile      выпуск в TestFlight (lane beta)
scripts/               ci-xcodegen.sh (XcodeGen для CI), make-icon.py (иконка)
.github/workflows/     ios.yml (проверки), testflight.yml (выпуск)
docs/                  проектные документы
```

## Сборка на Mac

Нужен Xcode 26 или новее.

```sh
brew install xcodegen
xcodegen generate
open Keliai.xcodeproj
```

В симуляторе запускается без подписи. Для своего iPhone создайте рядом с `Signing.xcconfig` файл
`Signing.local.xcconfig` со строкой `DEVELOPMENT_TEAM = <Team ID>`.

Тесты логики без Mac: `cd KeliaiKit && swift test` (Swift 6, Linux или macOS).

## CI

`.github/workflows/ios.yml` — на каждый push в `main` и каждый pull request:

- **kit** (Linux, контейнер `swift:6.2-noble`): `swift test` в `KeliaiKit`;
- **app** (`xcode-27`, последний стабильный Xcode 27): `xcodegen generate`, сборка Release для
  симулятора без подписи, затем `xcodebuild test` на самом новом доступном симуляторе iPhone.
  Журналы сборки и `tests.xcresult` сохраняются артефактом `ios-logs` на 7 дней.

Windows-разработчикам: компилятора Swift для iOS здесь нет, поэтому «собирается» значит «CI зелёный».

## Выпуск в TestFlight

`.github/workflows/testflight.yml` запускает `fastlane beta`: профиль App Store, ручная подпись
сертификатом «Apple Distribution», номер сборки — время UTC (`ГГГГММДДЧЧММ`), загрузка в TestFlight
для внутренних тестеров.

Запуск:

- вручную: Actions → **testflight** → Run workflow (поле «что проверять» — необязательное), или
  `gh workflow run testflight -f what_to_test="…"`;
- тегом: `git tag v1.0.1 && git push origin v1.0.1` — версия приложения берётся из тега.

Секреты — в окружении GitHub **`testflight`** (Settings → Environments):

| Секрет              | Что это                                                                        |
| ------------------- | ------------------------------------------------------------------------------ |
| `APPLE_TEAM_ID`     | Team ID команды Apple Developer                                                |
| `ASC_KEY_ID`        | ID ключа App Store Connect API (роли App Manager достаточно)                   |
| `ASC_ISSUER_ID`     | Issuer ID того же ключа                                                        |
| `ASC_KEY_P8`        | содержимое файла `.p8` целиком                                                 |
| `DIST_P12_BASE64`   | сертификат «Apple Distribution» с закрытым ключом (`.p12`) в base64            |
| `DIST_P12_PASSWORD` | пароль этого `.p12`                                                            |
| `DIST_CERT_ID`      | ID сертификата в App Store Connect API (`/v1/certificates`)                    |

До первого выпуска в аккаунте Apple должны существовать App ID `lt.tkeliai.keliai` и запись
приложения в App Store Connect. Профиль App Store fastlane создаёт сам.

## Иконка

`python scripts/make-icon.py` (нужен Pillow) заново рисует
`Keliai/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png` — 1024×1024, без альфа-канала.

## Документы

Написаны до начала разработки как задание на приложение; отдельные места описывают состояние
«до» (например, серверная часть входа с тех пор сделана). Литовские надписи интерфейса оставлены
как есть.

| Файл                                                             | О чём                                                                                  |
| ---------------------------------------------------------------- | -------------------------------------------------------------------------------------- |
| [`docs/01-context.md`](docs/01-context.md)                       | Что за система, роли, словарь LT↔RU, окружения                                         |
| [`docs/02-ios-architecture.md`](docs/02-ios-architecture.md)     | Как устроено приложение: SwiftUI, сеть, хранение, структура                            |
| [`docs/03-api.md`](docs/03-api.md)                               | Как приложение говорит с сервером: вход, заголовки, ошибки, даты, multipart            |
| [`docs/04-screens.md`](docs/04-screens.md)                       | Экраны телефонной версии: что показывают, какие вызовы API, жесты                      |
| [`docs/05-business-rules.md`](docs/05-business-rules.md)         | Правила на клиенте: время Вильнюса, 14 ч в день, шаги количеств, статусы, 409          |
| [`docs/06-backend-changes.md`](docs/06-backend-changes.md)       | Доработки сервера для нативного клиента (вход, заголовок сессии, OpenAPI)              |
| [`docs/07-apple-distribution.md`](docs/07-apple-distribution.md) | Apple Developer, подпись, TestFlight / частное распространение, App Review, приватность |
| [`docs/08-plan-and-questions.md`](docs/08-plan-and-questions.md) | Этапы, критерии готовности, открытые вопросы                                           |
| [`docs/reference/mobile-web-inventory.md`](docs/reference/mobile-web-inventory.md) | Опись веб-версии `/m` по коду (англ.): маршруты, вызовы API, ключи хранения, цвета |
| `AGENTS.md`, `CLAUDE.md`                                         | Правила для ИИ-агентов, работающих в репозитории                                       |
