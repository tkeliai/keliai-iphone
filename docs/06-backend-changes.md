# 06. Что нужно доделать в `keliai-app`, чтобы у системы было приложение для iPhone

Ответ на вопрос «что надо проекту». Сейчас сервер рассчитан **только на браузер**: сессия в cookie,
защита от CSRF по заголовку `Origin`, вход через перенаправление браузера. Нативный клиент
(`URLSession`) упрётся в это сразу. Ниже — изменения по приоритету, с указанием файлов.

> **Статус на 2026-10-24.** M1–M5 и S1–S4 **сделаны** в `keliai-app` (версии v43 и v43.1, проверены
> ревью). Точный контракт — `keliai-app/docs/spec.md` → «v43» и `keliai-app/docs/openapi.json`
> (схема безопасности `session` = заголовок `X-Keliai-Session`). Отличия от плана ниже: обмен кода —
> `POST /api/auth/native/token` (лимит 60 / 10 мин с IP); при заголовке сервер игнорирует cookie
> целиком; админ не может «Atjungti» свою текущую сессию. Открыто: S5 (боевой адрес), L1–L4.

Обозначения: **M** — без этого приложение не работает (блокер); **S** — нужно до раздачи людям;
**L** — позже, по решению компании.

## Сводка

| #  | Что                                                                          | Где в коде                                                          | Приоритет |
| -- | ---------------------------------------------------------------------------- | ------------------------------------------------------------------- | --------- |
| M1 | Вход из приложения: Entra через сервер → одноразовый код → токен сессии      | `apps/api/src/auth/*`                                               | M         |
| M2 | Токен сессии в заголовке `X-Keliai-Session` (не только cookie `sid`)         | `auth/session.guard.ts`, `auth/auth.service.ts`, `auth.controller.ts`, `app.ts:139` | M |
| M3 | Проверка `Origin` не должна блокировать запросы с токеном                    | `apps/api/src/app.ts` (~стр. 125–133)                               | M         |
| M4 | Модель `Session`: вид (web/native), устройство, срок, последнее использование | `apps/api/prisma/schema.prisma`, миграция                           | M         |
| M5 | Демо-вход для приложения (превью веток, локально)                            | `auth.controller.ts`, `auth.service.ts` (`demo`)                    | M         |
| S1 | OpenAPI: схема безопасности для токена, описание multipart-тел, новые маршруты | `apps/api/src/app.ts` (`documentFor`), контроллеры posts / voice / feedback | S |
| S2 | Минимальная версия приложения в `/api/auth/mode` (принудительное обновление) | `auth.controller.ts` (`mode`), `auth.schema.ts`, `config.ts`        | S         |
| S3 | Правило совместимости API (старые версии приложения живут неделями)          | `docs/architecture.md`, `CLAUDE.md`                                 | S         |
| S4 | Администрирование: список устройств пользователя и «Atjungti»                | `admin/*`, `apps/web/src/features/admin/*`                          | S         |
| S5 | Боевой адрес сервера (прод) — постоянный, вшивается в приложение             | решение + Entra redirect URI                                        | S         |
| L1 | Push-уведомления (APNs)                                                      | новый модуль                                                        | L         |
| L2 | Работа без связи (очередь отправки)                                          | идемпотентность всех «телефонных» маршрутов                         | L         |
| L3 | Universal Links (`apple-app-site-association`)                               | `infra/docker/nginx.conf`                                           | L         |
| L4 | Политика приватности (страница) — нужна Apple                                | статическая страница / сайт компании                                | S         |

Изменения Entra-регистрации для варианта входа M1 **не нужны**: перенаправление идёт на тот же
серверный `…/api/auth/callback`, который уже зарегистрирован для `app-dev` и `app-test`.

---

## Как сейчас устроен вход (что мешает)

- `GET /api/auth/login` (`auth.controller.ts`) → `AuthService.start()` строит URL Microsoft
  (Authorization Code + PKCE, `prompt=select_account`), кладёт `state/nonce/verifier` в
  подписанный cookie `oidc_flow` (10 мин) → 302 на Microsoft.
- `GET /api/auth/callback` → `AuthService.complete()` (проверка `ENTRA_ALLOWED_TENANTS`, e-mail,
  `oid`/`tid`) → `AuthService.login()` создаёт `User` (JIT), привязывает `AccessGrant`, создаёт
  `Session` (7 дней, в БД только `sha256` токена) → ставит cookie `sid` (`httpOnly`,
  `sameSite=lax`) → 302 на `APP_URL`.
- Каждый защищённый маршрут — `SessionGuard`: `AuthService.resolve(req.cookies.sid)`; роли берутся
  из БД на каждый запрос (снятие роли действует сразу).
- `app.ts`: хук `onRequest` отвечает **403 «Užklausos kilmė neleidžiama.»** на любой не-GET запрос,
  у которого `Origin` не равен `APP_URL`.

Почему «просто открыть логин во встроенном браузере» не работает: cookie, поставленный внутри
`ASWebAuthenticationSession` (или `SFSafariViewController`), живёт в хранилище браузера, **приложение
его прочитать не может**, а `URLSession` его не получит. WebView (`WKWebView`) для входа Microsoft
использовать нельзя (Microsoft и Apple это не рекомендуют; не работает SSO/MFA-брокер, условный
доступ). Значит, сервер должен **передать приложению токен** другим путём.

## M1. Вход из приложения (рекомендуемый вариант A — через сервер)

Идея: всё общение с Microsoft остаётся на сервере (как сейчас, конфиденциальный клиент с секретом),
а приложению в конце выдаётся одноразовый код, который оно меняет на токен сессии. Между
приложением и сервером — свой PKCE, чтобы перехват кода (другое приложение с той же
URL-схемой) ничего не дал.

```
iPhone                                   API (keliai-app)                         Microsoft Entra
  │ verifier = random(32B) b64url
  │ challenge = b64url(sha256(verifier))
  │ ASWebAuthenticationSession(
  │   url: /api/auth/native/start?challenge=…&redirect=keliai://auth,
  │   callbackURLScheme: "keliai")
  ├──────────────────────────────────────▶ start(): state/nonce/verifier (как сейчас)
  │                                        + native {challenge, redirect} → cookie oidc_flow
  │                                        302 ──────────────────────────────────────▶ вход, MFA
  │                                        ◀────────────── /api/auth/callback?code=…&state=…
  │                                        complete() — те же проверки (tenant, e-mail)
  │                                        flow.native есть → НЕ ставить sid;
  │                                        создать AuthCode {sha256(code), userId, challenge, 2 мин}
  │ ◀───────────── 302 keliai://auth?code=<одноразовый>
  │ POST /api/auth/native/token {code, verifier, device}
  ├──────────────────────────────────────▶ проверить код (не использован, не истёк),
  │                                        b64url(sha256(verifier)) == challenge,
  │                                        пометить использованным, Session{kind: NATIVE}
  │ ◀───────────── {token, expiresAt, me}
  │ Keychain ← token; дальше X-Keliai-Session: <token>
```

Что сделать на сервере:

1. **`GET /api/auth/native/start`** — параметры `challenge` (43 символа base64url) и `redirect`
   (строго из списка `NATIVE_REDIRECT_URIS`, по умолчанию `keliai://auth`; новый параметр в
   `config.ts`). Дальше — как `login()`: тот же `Throttle('auth:login', 20, 10 мин)`, тот же
   `oidc_flow`, только в его JSON добавить `native: { challenge, redirect }`.
2. **`GET /api/auth/callback`** — после `complete()`: если в `oidc_flow` есть `native` → вместо
   `setCookie('sid')` и редиректа на `APP_URL` создать код и сделать `302` на
   `${redirect}?code=…`; при ошибке — `${redirect}?error=1` (а не `APP_URL/?authError=1`).
   Для этого разделить `AuthService.login()` на две части: «найти/создать пользователя + привязать
   доступ» (как сейчас, с аудитом `IDENTITY_*`, `ACCESS_BOUND`) и «создать сессию нужного вида».
3. **Модель `AuthCode`** (или `NativeLoginCode`): `codeHash @id`, `userId`, `challenge`,
   `expiresAt` (≤ 2 мин), `usedAt?`. Чистить истёкшие при создании нового (как `Session` в `login()`).
4. **`POST /api/auth/native/token`** — тело (Zod `.strict()` в `packages/shared`):
   `{ code: string, verifier: string(43–128), device?: string(≤100) }` → `{ token, expiresAt, me }`
   (`me` — та же схема `Me`, чтобы сэкономить запрос). Ограничение частоты — как у `callback`.
   Аудит: `NATIVE_SESSION_CREATED` (устройство, версия приложения из `X-Keliai-Client`).
5. **Выход**: `POST /api/auth/logout` должен удалять и сессию из заголовка `X-Keliai-Session`
   (сейчас — только `req.cookies.sid`, `auth.controller.ts:87`).
6. Тот же PKCE-обмен — и для будущего Android, ничего iOS-специфичного на сервере нет.

Вариант B (не рекомендую для пилота): MSAL for iOS в приложении получает токены Microsoft, сервер
принимает ID/access token (`POST /api/auth/token`) и сам проверяет подпись (JWKS), `aud`, `iss`,
`tid` из `ENTRA_ALLOWED_TENANTS`, e-mail. Плюсы — SSO через Microsoft Authenticator, Conditional
Access. Минусы — в регистрации Entra надо добавить платформу «iOS / Mobile» и включить public
client (сейчас «Allow public client flows: No», `doks/entra-id-setup.md`), на сервере — второй путь
проверки личности, который легко сделать слабее первого. Если компания потребует Conditional
Access / брокер — вернуться к B.

## M2. Токен сессии в заголовке

- Заголовок: **`X-Keliai-Session: <64 hex>`** (формат тот же, что у `sid`: `/^\w{64}$/`).
- Почему не `Authorization: Bearer`:
  1. превью веток (`https://<ветка>.app-dev.tkeliai.lt`) закрыты nginx `auth_basic`
     (`infra/preview/nginx-https.conf`) — `Authorization` уже занят `Basic …`, второй такой заголовок
     не передать;
  2. на `/api/odata` `Authorization: Bearer` уже означает **API-ключ** `kel_…` (`odata.guard.ts`,
     `keyFromHeader`), а ключи намеренно открывают только OData.
- `AuthService.resolve(token, kind)`: заголовок → только сессии `kind = NATIVE`; cookie → только
  `kind = WEB`. Если заголовок есть — cookie **не смотреть** (как `ODataGuard`: «есть заголовок —
  проверяется только он»).
- Места, где сейчас читается `req.cookies.sid` и которые надо научить заголовку:
  `auth/session.guard.ts:17`, `auth/auth.controller.ts:62, 82, 87, 117`, `app.ts:139` (хук
  `/api/docs` — приложению не нужен, можно оставить), `odata/odata.guard.ts:46` (не нужно).
  Удобно сделать одну функцию `sessionTokenOf(req): { token, kind } | null`.
- «Žiūrėti kaip» (`POST /api/auth/view-as`) хранится в `Session.viewAsManagerId` — с заголовком
  работает так же, если `setViewAs` получает токен из `sessionTokenOf(req)`.

## M3. Проверка `Origin` (CSRF)

`app.ts`, хук `onRequest`: сейчас не-GET без правильного `Origin` → 403. Нужно пропускать:

- запросы с заголовком `X-Keliai-Session` (сессия не из cookie → CSRF невозможен: браузер не может
  отправить нестандартный заголовок на чужой сайт без CORS-preflight, а CORS в API не включён —
  и включать его **нельзя**);
- `POST /api/auth/native/token` и `POST /api/auth/native/demo` (до входа, cookie не используется).

Тесты (`apps/api/test/auth.integration.test.ts`): с заголовком без `Origin` → 200; с cookie без
`Origin` → 403 (как было); с заголовком **и** cookie → решает только заголовок; неверный токен в
заголовке + верный cookie → 401 (не откатываться к cookie).

Временный обход для самого первого прототипа приложения (до M3): вручную ставить заголовок
`Origin: <APP_URL>` в `URLRequest` — `URLSession` это позволяет. Только для разработки.

## M4. Модель `Session`

Сейчас (`schema.prisma`): `tokenHash`, `userId`, `expiresAt`, `viewAsManagerId`. Добавить:

```prisma
enum SessionKind { WEB NATIVE }
model Session {
  // …существующие поля
  kind        SessionKind @default(WEB)
  deviceName  String?     // «iPhone (Tomas)», из тела native/token
  client      String?     // «ios/1.0.0 (12)», из X-Keliai-Client
  createdAt   DateTime    @default(now())
  lastUsedAt  DateTime?   // обновлять не чаще раза в 10 мин (как ApiKey.lastUsedAt — 5 мин)
}
```

Срок жизни — **решение пользователя/компании**. Сейчас веб — 7 дней без продления; для телефона
это значит еженедельный вход в Microsoft на объекте. Предложение: `NATIVE_SESSION_DAYS=30`,
скользящий (продлевать при использовании, не чаще раза в сутки), абсолютный предел 180 дней.
Безопасность не страдает: роли проверяются на каждый запрос, снятие роли действует сразу, а
сессию можно отозвать (S4).

## M5. Демо-вход для приложения

`POST /api/auth/demo` ставит cookie. Нужен **`POST /api/auth/native/demo { persona }`** → `{ token,
expiresAt, me }`, только при `DEMO_MODE=true` (на проде API с `DEMO_MODE=true` не стартует, см.
`config.ts`). Нужен для: локальной разработки, превью веток (Entra туда не подключить — нельзя
`*`-адреса в redirect URI), автоматических UI-тестов и, возможно, проверки App Review (см. `07`).

## S1. OpenAPI для Swift-генератора

`docs/openapi.json` генерируется из Zod (`pnpm api:generate`, `apps/api/src/openapi/registry.ts`,
`documentFor` в `app.ts`). Для iOS:

- схема безопасности: `.addApiKey({ type: 'apiKey', in: 'header', name: 'X-Keliai-Session' }, 'session')`
  рядом с `.addCookieAuth('sid')`, и отметить контроллеры (`@ApiSecurity('session')`);
- **multipart-тела сейчас не описаны** (`requestBody` отсутствует): `POST /api/posts/{id}/photos`,
  `POST /api/voice/works`, `POST /api/feedback/{id}/screenshot` — добавить `@ApiBody` со схемой
  `multipart/form-data` (поля и `format: binary`), чтобы генератор сделал типизированный метод;
- новые маршруты `auth/native/*` — через `named()`/`body()`, как остальные;
- **`operationId` = имена методов контроллеров** (`PostsController_addPhotos`): переименование
  метода в API ломает сборку iOS-клиента. Записать это правило (S3).

## S2. Минимальная версия приложения

Опубликованную в TestFlight / App Store версию нельзя «откатить» на телефонах. Нужен рычаг:

- `config.ts`: `IOS_MIN_VERSION`, `IOS_LATEST_VERSION` (semver, по умолчанию пусто),
  `IOS_UPDATE_URL` (ссылка TestFlight / App Store);
- `GET /api/auth/mode` (публичный, приложение читает его первым): добавить
  `clients: { ios: { minVersion, latestVersion, updateUrl } }` — **только добавление полей**,
  веб их игнорирует;
- приложение шлёт `X-Keliai-Client: ios/<версия> (<сборка>)`; сервер пишет его в `Session.client`
  и (по желанию) в лог запросов. Версия ниже `minVersion` → приложение показывает блокирующий
  экран «Atnaujinkite programėlę».

## S3. Правило совместимости API

Сейчас веб и сервер выкатываются вместе, поэтому можно менять что угодно. С приложением нельзя:
на телефонах неделями живут старые версии. Добавить в `keliai-app/docs/architecture.md` и
`CLAUDE.md`:

- в ответах — только **добавление** полей; удаление/переименование поля или значения enum, которым
  пользуется приложение, — только после поднятия `IOS_MIN_VERSION`;
- новые обязательные поля во входных схемах — только с значением по умолчанию (иначе старое
  приложение получит 400 из-за `.strict()`/отсутствия поля);
- не переименовывать методы контроллеров (`operationId`);
- приложение со своей стороны терпит неизвестные значения enum и лишние поля (`docs/02`).
- По желанию: в CI — `oasdiff breaking <openapi последнего релиза iOS> docs/openapi.json`.

## S4. Устройства в администрировании

Сейчас «Administravimas → Naudotojai» показывает только число сессий (`admin.service.ts:348–362`).
Добавить: список сессий пользователя (вид, устройство, версия, последнее использование) и кнопку
«Atjungti» (удалить сессию, аудит `SESSION_REVOKED`). Для потерянного телефона это единственный
быстрый способ закрыть доступ (снятие ролей — второй).

## S5. Боевой адрес

Релизная сборка содержит адрес сервера. `app-dev` / `app-test` для этого не годятся (dev и пилот).
Нужно выбрать прод-домен (например `app.tkeliai.lt` — решение компании), добавить его callback в
Entra (как для веба) и вписать в приложение. Пока прода нет — TestFlight-сборки указывают на
`app-test.tkeliai.lt` (пилот), а адрес можно сменить скрытой настройкой.

**Решение 2026-10-24: две версии приложения из одного кода** (две схемы сборки в Xcode):

| Версия        | Bundle ID (пример)       | Сервер                                   | Схема возврата       |
| ------------- | ------------------------ | ---------------------------------------- | -------------------- |
| «Keliai TEST» | `lt.tkeliai.keliai.test` | `app-dev.tkeliai.lt` (выдуманные данные) | `keliai-test://auth` |
| «Keliai»      | `lt.tkeliai.keliai`      | пилот `app-test.tkeliai.lt`, потом прод  | `keliai://auth`      |

Обе ставятся на один телефон (разные bundle ID и иконки — у TEST, например, оранжевая полоса). Схемы
обязаны различаться: две программы с одной схемой `keliai://` перехватывают вход друг у друга. Сервер
`app-dev` должен разрешить `keliai-test://auth` (`NATIVE_REDIRECT_URIS` в `.env` на VPS) — сделать,
когда TEST-сборка дойдёт до TestFlight. Скрытая смена адреса остаётся только в TEST-версии.
Срок сессии приложения 30 дней с последнего использования (не дольше 180) — компания согласилась.

## L1. Push-уведомления (APNs) — по желанию

Сейчас у API нет ни уведомлений, ни фоновых задач (cron нет; на Azure до 3 реплик —
одновременная отправка из нескольких копий). Если компания захочет:

- модель `DeviceToken { id, userId, sessionId?, token, environment (sandbox|production), bundleId, createdAt, lastSeenAt }`;
- `PUT /api/devices/apns` (регистрация), удаление при выходе / отзыве сессии / ответе APNs 410;
- отправка: HTTP/2 к `api.push.apple.com` с JWT (ключ `.p8`, Team ID, Key ID) — встроенный
  `node:http2` + `node:crypto` (ES256), без сторонних сервисов; ключ — в секреты (`.env`, Key Vault);
- таблица «исходящих» (outbox) в той же транзакции, что и изменение, отправка после commit;
- какие события — решает компания: техника назначена/перенесена на мой объект, комментарий к моей
  записи журнала, предложение сверки факта принято/отклонено, ответ на «Pranešti»,
  напоминание вечером «не введены часы».

**Состояние 2026-12-12 (сервер — ветка `v114-ios-push`, приложение — код готов, не собиралось):**

- сервер: таблица `ApnsDevice`, `POST /api/reminders/push/apns` `{token, environment}` и
  `push/apns/remove` `{token}` (только с `X-Keliai-Session`), `push/test` шлёт и в приложение,
  `GET /api/reminders` → `push.apns` (включён ли APNs на сервере). Отправляются те же уведомления,
  что и Web Push: напоминания раз в день, новая задача, поломка техники, сводка путевых листов.
  Устройство получает уведомления, пока в приложении есть живая сессия; при выходе запись удаляется;
- приложение: `Keliai/App/PushNotifications.swift` (`AppDelegate`, `PushCenter`), раздел
  «Pranešimai šiame įrenginyje» в «Priminimai», переход по касанию (`PushRoute`), удаление токена
  при выходе. Среда: сборка из Xcode — `sandbox`, TestFlight / App Store — `production`;
- **не сделано, пока у App ID нет Push Notifications:** в `project.yml` нет `aps-environment`
  (см. `07-apple-distribution.md`). Без него iOS не выдаёт токен, экран показывает «Šioje programėlės
  versijoje pranešimai į telefoną dar neįjungti.».

## L2. Работа без связи — по желанию

Решение 2026-09-16: офлайн не нужен. Если компания передумает (объекты вне покрытия), то до
очереди отправки в приложении нужно на сервере:

- у всех «телефонных» изменяющих маршрутов — ключ идемпотентности. Сейчас он есть только у
  `PUT /api/timesheet/cell` (`clientOperationId`) и создания записей (`POST /api/entries`).
  `PUT /api/field/progress` задаёт абсолютное количество (повтор безопасен), а вот
  `POST /api/posts`, `POST /api/posts/{id}/comments`, загрузка фото при повторе создадут дубли;
- правило конфликтов (последняя запись выигрывает или 409 по `version`);
- закрытый месяц (`PeriodLock`) может закрыться, пока запись лежит в очереди — приложение должно
  показать отказ.

## L3. Universal Links — по желанию

Файл `https://<прод>/.well-known/apple-app-site-association` (в `infra/docker/nginx.conf`
`location = /.well-known/apple-app-site-association { default_type application/json; … }`)
с Team ID и Bundle ID. Даёт: ссылки `https://…/m/...` из почты/Teams открываются в приложении;
можно использовать `ASWebAuthenticationSession.Callback.https(host:path:)` (iOS 17.4+) вместо схемы
`keliai://`. Для пилота не нужно.

## L4. Политика приватности

Apple требует URL политики приватности для любого приложения (и для частного через Apple Business
Manager). Что собирает приложение: имя и e-mail (Microsoft), фото объектов, геопозиция записи журнала
(если включена), **голос → Google Gemini** (сервер отправляет запись в Gemini, сама запись не
хранится — `docs/spec.md` v28; для прода — платный уровень Gemini и DPA). Страница — на сайте
компании или статикой в `apps/web/public`.

## Что НЕ нужно менять

- CORS — не включать (нативному клиенту он не нужен, а вебу навредит).
- Ограничения частоты, `trustProxy`, лимиты тел (`bodyLimit` 16 КБ для JSON, nginx 60 МБ) — подходят.
  Одно замечание: вход — 20 попыток за 10 мин **на IP**, а мобильные операторы часто выводят многих
  абонентов через один адрес (CGNAT). Для пилота с 30-дневными сессиями этого хватает, но если в
  первый день все войдут разом и получат 429 — причина здесь (`common/rate-limiter.ts`).
- Хранение фото, `sharp`, миниатюры — подходят (приложение само уменьшает фото до 2000 px JPEG).
- Модули/feature flags — приложение читает тот же `GET /api/auth/mode`.

## Порядок работ и проверка

1. M4 → M2 → M3 → M1 → M5 (одна ветка, например `ios-auth`), интеграционные тесты на каждый пункт
   (`pnpm test:prepare && pnpm test:integration`), `pnpm api:generate`, обновить `docs/spec.md`
   (новая версия, раздел «Vartai mobiliajai programėlei»), `docs/architecture.md` (таблица
   «Saugumas»: сессия-заголовок, Origin), `docs/roles.md` при S4.
2. `pnpm preview push` → `https://ios-auth.app-dev.tkeliai.lt` — приложение проверяет демо-вход
   (M5) с этим адресом.
3. Выкатить на `app-dev` → проверить Entra-вход из приложения (M1) настоящей учётной записью.
4. S1–S4 до раздачи TestFlight людям; S5 — до App Store / Apple Business Manager.
