# 02. Архитектура iOS-приложения

Рекомендации; где написано «решить» — спросить пользователя (список — `docs/08`).

## Платформа

| Что                  | Решение                                                                                                   |
| -------------------- | --------------------------------------------------------------------------------------------------------- |
| Язык / UI            | Swift 6 (строгая проверка параллелизма), SwiftUI; UIKit — только обёртки там, где SwiftUI не хватает       |
| Устройства           | только iPhone, портрет                                                                                     |
| Минимальная iOS      | **iOS 17.0** (нужны `@Observable`, `.scrollTargetBehavior`, `MapPolyline`, новый `Map`). Решить после ответа компании, какие iPhone у мастеров: iOS 17 ставится на iPhone XS/XR и новее |
| Сборка               | Xcode 26+ (обязательно для загрузки в App Store Connect с 2026-04-28); в iOS 26 приложение автоматически получает новый стиль системы («Liquid Glass») для стандартных элементов |
| Тема                 | светлая (как веб), `UIUserInterfaceStyle = Light`                                                          |
| Язык интерфейса      | только литовский (`lt`), String Catalog (`Localizable.xcstrings`), исходные строки — литовские              |
| Зависимости          | только Apple SDK + по желанию `apple/swift-openapi-generator`, `swift-openapi-runtime`, `swift-openapi-urlsession` (SPM). Без Alamofire, Firebase, аналитики, сторонних SDK |

## Структура проекта

```
Keliai/
  App/            KeliaiApp.swift, RootView (ворота: mode → me → роли), AppState (@Observable)
  Core/
    Environment/  ServerEnvironment (prod / test / dev / превью / свой адрес), выбор в отладке
    Network/      APIClient (actor), APIError, заголовки, multipart, загрузчик фото с токеном
    Auth/         AuthService (ASWebAuthenticationSession + PKCE), Keychain, демо-вход
    Model/        LocalDate, ClockTime (HH:MM), Feature, Role, Position, генерированные типы
    Rules/        лимиты и вычисления из docs/05 (чистые функции + тесты)
    UI/           цвета, DayHeader, SiteChip, SwipeRow-обёртки, HoursSheet, TimeRangePicker, ErrorBanner
  Features/
    Home/  People/  Week/  Machinery/  Works/  Sites/  Journal/  Voice/  Orders/  Feedback/  More/
KeliaiTests/      Swift Testing: Rules, LocalDate, кодирование тел запросов (strict), PKCE
KeliaiUITests/    сценарии против превью/демо (вход персоной foreman → часы → работы)
openapi/          openapi.json (копия из keliai-app) + openapi-generator-config.yaml
```

Каждая папка `Features/<X>` — экран(ы) + `@Observable` модель экрана, которая зовёт `APIClient`.
Деление совпадает с модулями сервера (`field`, `machinery`, `posts`, `voice`, `feedback`), чтобы
легко прятать выключенные модули (`mode.features`).

## Состояние и данные

- `AppState` (`@Observable`, `@MainActor`): `mode`, `me`, выбранная дата (`LocalDate`, сегодня по
  Вильнюсу при запуске и при возврате из фона), выбранный объект, вид людей; пересчёт «сегодня» —
  по `scenePhase == .active`.
- Модель экрана грузит данные при появлении (`.task`), при смене даты/объекта, при возврате из
  фона и после своих изменений. Pull-to-refresh (`.refreshable`) — да (в вебе его нет, а в приложении
  ожидается).
- **Оптимистичные изменения**, как в вебе: значение меняется сразу, запрос уходит; ошибка →
  вернуть прежнее и показать сообщение сервера. Повторы — с тем же `clientOperationId`.
- Последовательные пакетные действия («Kaip vakar», «Visiems», «Įrašyti pažymėtus») — по одному
  запросу, последовательно, с индикатором «N / M» и итогом ошибок.
- Локальной базы данных нет (офлайн не нужен — решение 2026-09-16). Можно держать последний ответ
  экрана в памяти, чтобы при повторном открытии сразу что-то показать.
- `UserDefaults` — только настройки интерфейса (таблица в `docs/04`); Keychain — токен сессии и
  (в отладке) логин/пароль nginx превью.

## Сеть

- Один `APIClient` (actor) на сервер: `URLSession` с `httpAdditionalHeaders`:
  `X-Keliai-Session: <токен>`, `X-Keliai-Client: ios/<CFBundleShortVersionString> (<CFBundleVersion>)`,
  `Accept: application/json`, `Accept-Language: lt`; для превью — `Authorization: Basic …`.
- JSON: даты-дни — `LocalDate` (`"YYYY-MM-DD"`), время — `ClockTime` (`"HH:MM"`), отметки
  времени — ISO 8601 с долями секунды. Перечисления — **терпимы к неизвестным значениям** (свой
  `init(from:)` с `.unknown(String)`), лишние поля в ответах — игнорировать.
- Тела запросов — ровно поля схемы, без `null` там, где поле необязательно (`.strict()` на сервере:
  лишнее поле → 400). Отдельно: `startTime: null` означает «убрать время» — это не то же самое,
  что не передать поле. Кодировать явно.
- Ошибки — `docs/03` («Ошибки»): показывать `message` с сервера как есть.
- Генерация типов: `swift-openapi-generator` по `openapi/openapi.json` → типы и клиент для JSON-маршрутов;
  multipart (фото, голос, снимок) — вручную, пока в OpenAPI нет описания тел (`docs/06`, S1).
  Если генератор спотыкается о схемы Zod — писать `Codable` вручную для ~25 нужных маршрутов
  (список — `docs/03`), но сверять с `openapi.json`.

## Вход

`ASWebAuthenticationSession` (`AuthenticationServices`) на
`/api/auth/native/start?challenge=…&redirect=keliai://auth`, `callbackURLScheme: "keliai"`,
`prefersEphemeralWebBrowserSession = true` (не подхватывать чужую Microsoft-сессию из Safari и не
показывать системный вопрос «… хочет использовать … для входа»; цена — пароль Microsoft при каждом
входе, но вход нужен раз в 30 дней). Затем `POST /api/auth/native/token` → токен в Keychain
(`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, без синхронизации iCloud). Подробно — `docs/06`, M1.
401 на любом запросе → удалить токен, экран входа. Face ID для открытия приложения — не нужно (решить).

## Возможности устройства

| Что               | Как                                                                                               |
| ----------------- | ------------------------------------------------------------------------------------------------- |
| Камера            | `UIImagePickerController(sourceType: .camera)` в `UIViewControllerRepresentable` (просто и надёжно) |
| Галерея           | `PhotosPicker` (`PhotosUI`), `maxSelectionCount: 5`, без разрешения на медиатеку                  |
| Уменьшение фото   | `UIGraphicsImageRenderer`: длинная сторона ≤ 2000 px, `jpegData(compressionQuality: 0.82)`; HEIC → JPEG; ориентация учтена (`UIImage` уже повёрнут) |
| Загрузка фото     | multipart, поле `photos`, имя файла любое (`1.jpg`), `Content-Type: image/jpeg`; лучше в фоне (`URLSession` upload task), чтобы не терять при сворачивании |
| Показ фото        | свой загрузчик: `URLRequest` с заголовком сессии + `NSCache`/`URLCache` (`AsyncImage` заголовки не умеет) |
| Голос             | `AVAudioSession(.record)`, `AVAudioRecorder`: `kAudioFormatMPEG4AAC`, моно, 22 050 Гц, ~32 кбит/с → 90 с ≈ 0,4 МБ; файл `.m4a`, тип `audio/mp4`, поле `audio` |
| Геопозиция        | `CLLocationManager` (`whenInUse`), одна точка с точностью, таймаут 10 с; округлить до 6 знаков |
| Карта             | на телефоне в вебе карты нет; «Vieta žemėlapyje» → открыть Apple Maps (`MKMapItem`) по координатам |
| Снимок экрана     | `UIGraphicsImageRenderer` + `window.drawHierarchy(in:afterScreenUpdates:)` до открытия листа «Pranešti», JPEG 0,85 |
| Тактильный отклик | `.sensoryFeedback(.success, …)` при сохранении часов/количества                                   |
| Сеть есть/нет     | `NWPathMonitor` → значок в Daugiau и понятная ошибка «Nėra ryšio.»                               |

## Обновления и совместимость

- При запуске и возврате из фона — `GET /api/auth/mode`; если сервер сообщает
  `clients.ios.minVersion` выше текущей версии → блокирующий экран «Atnaujinkite programėlę» со
  ссылкой `updateUrl` (`docs/06`, S2). Пока сервер этого не умеет — поле просто отсутствует.
- Выключенный модуль (нет в `mode.features`, или маршрут вернул 404 «Modulis išjungtas.») → убрать
  вкладку/плитку, не показывать ошибку.

## Тесты

- Swift Testing: `LocalDate` (Вильнюс около полуночи, переход на летнее время), лимиты 840/1440,
  шаги количеств, промежуток «от–до» через полночь, битовые маски дней, кодирование тел (нет
  лишних ключей), PKCE (`challenge` от `verifier` совпадает с серверным алгоритмом).
- UI-тесты (XCUITest) против превью ветки с демо-входом: персона `foreman` → поставить 8 ч → «Kaip
  vakar» → факт работы ✓ → выход.
- Проверка на настоящем iPhone на объекте: перчатки, солнце, слабая связь (Network Link
  Conditioner «3G» / «Edge»).
