# 07. Apple: Mac, аккаунт, подпись, раздача, проверка

Факты проверены 2026-10-18 (ссылки внизу). Цены и сроки Apple меняет — перед покупкой сверить.

## Что нужно физически

| Что                              | Зачем                                                                                   | Варианты                                                                                       |
| -------------------------------- | --------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------- |
| **Mac с Xcode 26 или новее**     | Swift/SwiftUI собирается только в Xcode; с **2026-04-28** App Store Connect принимает сборки только из Xcode 26 / iOS 26 SDK | свой Mac (лучше Apple Silicon, например Mac mini); аренда облачного Mac (MacinCloud, MacStadium, AWS EC2 Mac); Xcode Cloud — только сборка/тесты/TestFlight, писать и отлаживать там нельзя |
| **iPhone для проверки**          | камера, микрофон, жесты, реальная сеть; симулятор есть только на Mac                    | телефон пользователя/DV; включить «Developer Mode» (Настройки → Конфиденциальность и безопасность) |
| **Git-хостинг**                  | перенос кода Windows ⇄ Mac; Xcode Cloud работает только с GitHub / GitLab / Bitbucket   | iOS-репозиторий — на GitHub (сборка и тесты — GitHub Actions)                        |
| **Apple Developer Program**      | подпись, TestFlight, App Store / частная раздача                                        | на **компанию**, см. ниже                                                                       |

На Windows можно: писать Swift-код (без проверки компилятором), документы, серверные изменения.
Нельзя: собрать, запустить, подписать, отправить в TestFlight.

## Apple Developer Program — на компанию, не на частное лицо

- Членство — **99 USD в год**. Регистрировать как **организацию** (UAB «Telšių keliai»): нужен
  **номер D-U-N-S** (бесплатно, проверить/получить через страницу Apple для D-U-N-S), юридическое
  право подписывать соглашения от имени компании, сайт/домен компании (`tkeliai.lt`), рабочий
  e-mail на этом домене.
- Account Holder — человек со стороны компании (директор или уполномоченный). Разработчик (или
  пользователь-подрядчик) добавляется в команду App Store Connect с ролью **Admin** или **App
  Manager** + доступ к Certificates.
- Не регистрировать приложение на личный аккаунт разработчика: перенос приложения между аккаунтами
  потом возможен не всегда и хлопотен, а частное распространение через Apple Business Manager
  делается от имени разработчика-организации.
- Регистрация с D-U-N-S занимает от нескольких дней до пары недель — **начать заранее**, это самый
  длинный по времени пункт.

Внутри членства: **Xcode Cloud — 25 часов сборки в месяц бесплатно** (для этого проекта хватает с
запасом), TestFlight — бесплатно.

## Идентификаторы и подпись

- Bundle ID — предложение `lt.tkeliai.keliai` (решить до первой сборки: потом не меняется).
- Название на экране «Домой» — `Keliai` (как `short_name` в PWA). Иконка — из
  `keliai-app/apps/web/public/icons/icon-512.png` (нужна версия 1024×1024 без прозрачности).
- URL-схема для входа — `keliai` (`keliai://auth`, см. `06`, M1).
- Подпись — «Automatically manage signing» в Xcode с командой компании.
- Capabilities: на старте ничего особого. Позже — Push Notifications (L1), Associated Domains (L3).
  Push (2026-12-12: App ID — Push Notifications **включено**, права `aps-environment` в приложении
  **добавлены**, профиль перевыпускает `get_provisioning_profile` сам; ключ APNs (Sandbox &
  Production) создан и подключён к пилотному серверу). Порядок был такой: 1) в Apple Developer у App ID включить Push Notifications;
  2) создать ключ APNs (.p8) — он нужен только серверу (`APNS_KEY_ID`, `APNS_TEAM_ID`,
  `APNS_PRIVATE_KEY`), в этот репозиторий не кладётся; 3) добавить два файла прав с ключом
  `aps-environment` — `Keliai/KeliaiDebug.entitlements` (`development`) и
  `Keliai/KeliaiRelease.entitlements` (`production`: подпись выпуска ручная, значение должно
  совпасть с профилем App Store) — и в `project.yml` у цели `Keliai` в `settings.configs`
  указать `CODE_SIGN_ENTITLEMENTS` для `Debug` и `Release`; 4) профиль распространения после
  шага 1 выпустить заново (`get_provisioning_profile` — один раз с `force: true`).
  Раньше шага 1 добавлять нельзя — подпись сборки TestFlight упадёт.
- `ITSAppUsesNonExemptEncryption = NO` в `Info.plist` (только стандартный HTTPS) — иначе каждая
  сборка спрашивает про экспорт шифрования.
- `PrivacyInfo.xcprivacy` (Privacy Manifest) — обязателен, если используются API с «обязательной
  причиной»; `UserDefaults` — из их числа (причина `CA92.1`). Лежит в
  `Keliai/Resources/PrivacyInfo.xcprivacy` (в `project.yml` — явно в ресурсы): трекинга нет, типы
  данных — как в таблице «App Privacy» ниже, всё «App Functionality». Тест
  `KeliaiTests/AppleRequirementsTests.swift` проверяет, что манифест и тексты разрешений попали в
  пакет приложения.

## Тексты разрешений (`Info.plist`, на литовском)

| Ключ                                   | Текст (предложение)                                                         | Когда нужен                 |
| -------------------------------------- | --------------------------------------------------------------------------- | --------------------------- |
| `NSCameraUsageDescription`             | «Fotografuoti objekto žurnalo įrašui.»                                      | кнопка «Fotografuoti»       |
| `NSMicrophoneUsageDescription`         | «Pasakyti, ką padarėte — atlikti darbai įvedami balsu.»                     | «Pasakyti» (модуль `voice`) |
| `NSLocationWhenInUseUsageDescription`  | «Pažymėti, kurioje objekto vietoje padarytas žurnalo įrašas.»              | место записи журнала        |

Галерея через `PhotosPicker` разрешения **не требует** (выбор идёт вне процесса приложения) —
`NSPhotoLibraryUsageDescription` не нужен, если не читать медиатеку напрямую.

## Раздача: что выбрать

| Способ                               | Кому                                         | Проверка Apple                 | Ограничения                                         |
| ------------------------------------ | -------------------------------------------- | ------------------------------ | --------------------------------------------------- |
| **TestFlight — внутренние тестеры**  | до 100 человек — члены команды App Store Connect | нет                            | сборка живёт 90 дней; каждому нужна роль в App Store Connect |
| TestFlight — внешние тестеры         | до 10 000, приглашение по e-mail или публичная ссылка | Beta App Review (облегчённая) | сборка 90 дней                                      |
| **Apple Business Manager — Custom App** | только своя организация                    | обычная App Review             | у компании должен быть ABM (бесплатно, тоже D-U-N-S); установка через MDM (например Intune) или коды; приложение не должно было быть публичным |
| App Store — Unlisted                 | любой по прямой ссылке, в поиске не видно    | обычная App Review             | заявка в Apple                                      |
| App Store — публично                 | все                                          | обычная App Review             | смысла нет — внутренняя система                     |
| Apple Developer Enterprise Program   | —                                            | —                              | 299 USD, строгие условия; **не подходит**           |

**Рекомендация**: пилот (два объекта: их руководители работ (DV) и руководитель проекта (PV)) — **TestFlight**
(внутренние тестеры, без проверки Apple; или внешние по ссылке, если не хочется заводить людям
роли в App Store Connect). Постоянно — **Apple Business Manager Custom App**, если у компании есть
MDM (Intune входит в часть планов Microsoft 365 — спросить), иначе **Unlisted App Store**.

## App Review: как пройти с входом только через Microsoft

Проверяющему Apple нужен рабочий вход. Варианты:

1. Отдельная учётная запись Entra для проверяющего с ролью — **плохо**: в системе нет бригад (v5),
   любой с ролью видит все объекты компании → проверяющий увидит настоящие данные.
2. **Демо-сервер** (рекомендуется): отдельный экземпляр с `DEMO_MODE=true`
   (`ALLOW_DEMO_IN_PRODUCTION=true`), выдуманными данными (`demo-scenario`) и **без** nginx-пароля;
   в приложении — скрытый выбор сервера (например, 5 касаний по логотипу на экране входа →
   «Demonstracinė aplinka» → выбор персоны «Darbų vadovas»). В «App Review Information» описать
   шаги. Требует M5 из `06`.

Остальное по правилам Apple:

- **Sign in with Apple не нужен**: приложение входит только через существующие учётные записи
  компании (исключение для enterprise/business-приложений, Guideline 4.8).
- **Удаление аккаунта** (Guideline 5.1.1(v)) обязательно только если в приложении можно создать
  аккаунт. Здесь аккаунты выдаёт работодатель (Entra + доступ в системе) — написать это в заметках
  для проверки.
- **Минимальная функциональность** (4.2) — нативное приложение с камерой, голосом, картами её
  выполняет (поэтому WebView-обёртка и не рассматривалась).

## App Privacy («этикетка» в App Store Connect)

| Тип данных                 | Собирается | Связано с человеком | Зачем                         |
| -------------------------- | ---------- | ------------------- | ----------------------------- |
| Имя, e-mail                | да         | да                  | работа приложения (вход)      |
| Фото                       | да         | да                  | журнал объекта                |
| Аудио                      | да (не хранится; обрабатывает Google Gemini по поручению компании) | да | голосовой ввод работ |
| Точная геопозиция          | да, если включено место записи | да      | журнал объекта                |
| Идентификатор пользователя | да         | да                  | работа приложения             |
| Трекинг / реклама          | **нет**    | —                   | —                             |

Плюс URL политики приватности (`06`, L4).

## Сборка и выпуск (на Mac)

1. Xcode → схема `Keliai`, конфигурация Release, `Product → Archive`.
2. Organizer → `Distribute App → App Store Connect → Upload`.
3. App Store Connect → TestFlight: заполнить «What to Test», добавить тестеров.
4. Номер версии (`CFBundleShortVersionString`, semver `1.2.0`) — для людей и для
   `IOS_MIN_VERSION` на сервере; номер сборки (`CFBundleVersion`) — растёт с каждой загрузкой.
5. Позже — Xcode Cloud: workflow «push в `main` → тесты → TestFlight (внутренние тестеры)».

## Источники

- [Apple: SDK minimum requirements](https://developer.apple.com/news/upcoming-requirements/) —
  с 2026-04-28 сборки только из Xcode 26 / iOS 26 SDK; с апреля 2027 — только из iOS 27 SDK
  (предупреждение ITMS-90725), поэтому CI с 2026-12-12 собирает на раннере `xcode-27`.
- [Apple: Submit your apps](https://developer.apple.com/ios/submit/).
- [Apple: Get started with Xcode Cloud](https://developer.apple.com/xcode-cloud/get-started) — 25
  часов в месяц в составе Apple Developer Program.
- [WWDC20: Distribute apps to businesses and schools (custom apps)](https://developer.apple.com/videos/play/wwdc2020/10667).
- [Apple Developer Forums: custom app distribution via Apple Business Manager](https://developer.apple.com/forums/thread/849725).
- [Обзор частного распространения custom-приложений](https://instabug.com/blog/private-app-distribution-for-custom-ios-apps)
  (сторонний; требования к D-U-N-S и «не было публичным» — сверить на сайте Apple).
