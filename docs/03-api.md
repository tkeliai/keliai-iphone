# 03. API для приложения

Сервер — REST, JSON, префикс `/api`. Контракт — `keliai-app/docs/openapi.json` (OpenAPI 3.0.0,
119 путей, 175 схем), генерируется из Zod командой `pnpm api:generate`. Swagger UI —
`<сервер>/api/docs` (только руководителям, нужна сессия браузера). Ниже — то, что нужно телефону.
Маршруты `auth/native/*` и заголовок `X-Keliai-Session` **ещё не существуют** — их добавляет
`docs/06`.

## Адреса и заголовки

| Окружение  | Базовый адрес                          | Вход в приложении                   | Особенность                         |
| ---------- | -------------------------------------- | ----------------------------------- | ----------------------------------- |
| превью     | `https://<ветка>.app-dev.tkeliai.lt`   | демо (`native/demo`)                | nginx `auth_basic` → `Authorization: Basic` (логин/пароль: `pnpm preview access` в `keliai-app`) |
| dev        | `https://app-dev.tkeliai.lt`           | Microsoft (`native/start`)          | выдуманные данные                   |
| пилот      | `https://app-test.tkeliai.lt`          | Microsoft                           | **настоящие данные** — не тестировать запись |
| локально   | `http://<IP-компьютера>:3100`          | демо                                | API слушает `HOST=127.0.0.1` — для телефона нужен `HOST=0.0.0.0`; для `http` — исключение ATS (`NSAllowsLocalNetworking`) только в Debug |

Каждый запрос:

```
X-Keliai-Session: <64 hex>            ← после входа (docs/06, M2)
X-Keliai-Client: ios/1.0.0 (7)        ← версия и номер сборки
Accept: application/json
Content-Type: application/json        ← для JSON-тел (лимит тела 16 КБ)
Authorization: Basic …                ← только превью (nginx)
```

## Вход и сессия

| Запрос                                              | Что                                                                                 |
| --------------------------------------------------- | ----------------------------------------------------------------------------------- |
| `GET /api/auth/mode` (публичный)                    | `Mode`: `demo`, `prototype`, `notice {kind: prototype\|pilot, text}`, `preview {branch, commit}`, `features[]`, `rules.oneSitePerDay`; позже `clients.ios` (`docs/06`, S2). Читать первым и при возврате из фона |
| `GET /api/auth/native/start?challenge&redirect` *   | открыть в `ASWebAuthenticationSession`; итог — `keliai://auth?code=…` или `?error=1` |
| `POST /api/auth/native/token` *                     | `{code, verifier, device}` → `{token, expiresAt, me}`                               |
| `POST /api/auth/native/demo` *                      | `{persona}` → `{token, expiresAt, me}` (только `mode.demo`)                         |
| `GET /api/auth/me`                                  | `Me`: `id, email, name, roles[], crewId, position, viewAs?, canViewAs?`             |
| `POST /api/auth/logout`                             | удалить сессию (с `X-Keliai-Session` — после `docs/06`, M1 п.5) → 204                |
| `GET/POST /api/auth/view-as`                        | «Žiūrėti kaip» (только `canViewAs`)                                                  |

`*` — новые маршруты из `docs/06`.

## Ошибки

Тело ошибки: `{ "statusCode": 409, "message": "Laikotarpis užrakintas. Įrašų keisti negalima." }`;
`message` бывает массивом строк — склеить через «; ». Тексты уже литовские и понятные —
**показывать как есть**. Если тела нет — «Nepavyko atlikti veiksmo. Bandykite dar kartą.»

| Код | Когда                                                                           | Что делать в приложении                                       |
| --- | ------------------------------------------------------------------------------- | ------------------------------------------------------------- |
| 400 | неверное тело/параметр (Zod, `.strict()` — лишнее поле тоже 400), «Neteisingas identifikatorius.» | показать `message`; это ошибка приложения — записать в лог |
| 401 | нет/истекла сессия («Prisijunkite iš naujo.»)                                   | удалить токен → экран входа                                   |
| 403 | «Prieiga dar nesuteikta.» (нет ролей) / нет права на действие / «Užklausos kilmė neleidžiama.» (нет `Origin` — до `docs/06`, M3) | первое — экран «Laukiama prieigos»; остальное — `message` |
| 404 | «Modulis išjungtas.» (модуль выключен) / «Įrašas nerastas.»                    | модуль — спрятать вкладку; запись — обновить экран            |
| 409 | закрытый месяц, устаревшая `version`, занятый `clientOperationId`, «Toks įrašas jau yra.», правила факта | показать `message`, перечитать данные экрана |
| 413 | тело больше лимита nginx (60 МБ) / API                                           | «Per didelis failas» — уменьшить фото                         |
| 429 | лимит частоты (литовский текст)                                                  | показать, не повторять автоматически                          |
| 5xx | «Vidinė klaida. Bandykite vėliau.»                                              | показать; повтор вручную                                      |
| —   | нет сети / таймаут                                                              | «Nėra ryšio.»; изменения повторять с тем же `clientOperationId` |

Лимиты частоты: общий 300/мин на IP; вход 20 за 10 мин на IP; голос 40/ч на человека; фото журнала
30 за 10 мин; снимок «Pranešti» 20 за 10 мин.

## Маршруты, нужные телефону

E1 — первый этап, E2 — второй (`docs/04`). Схемы — имена из `openapi.json → components.schemas`.

| Этап | Запрос                                         | Параметры / тело                                                     | Ответ                    |
| ---- | ---------------------------------------------- | -------------------------------------------------------------------- | ------------------------ |
| E1   | `GET /api/workspace`                           | `month=YYYY-MM&page=1` (нужны только `sites[]`)                      | `Workspace`              |
| E1   | `GET /api/field/day`                           | `siteId, date`                                                        | `FieldDay` (`people`, `otherPeople`, `works`, `behindWorks`, `otherWorks`, `locked`, `estimateId`, `previousDate`) |
| E1   | `GET /api/field/week`                          | `siteId, from` (понедельник)                                          | `FieldWeek`              |
| E1   | `GET /api/field/works`                         | `date, scope=mine\|all`                                               | `FieldWorks`             |
| E1   | `PUT /api/timesheet/cell`                      | `CellInput {employeeId, siteId, workDate, durationMinutes, startTime?, endTime?, clientOperationId}` | `CellResult {cell}` |
| E1   | `PUT /api/field/progress`                      | `ProgressInput {estimateLineId, date, quantity, note?}`               | `Ok`                     |
| E1   | `GET /api/machinery/hours`                     | `siteId, date`                                                        | `MachineHoursDay`        |
| E1   | `PUT /api/machinery/hours`                     | `MachineHoursInput {machineId, siteId, date, minutes, operatorId?, note?, operatorHours}` | `MachineHoursResult {day, operatorEntry}` |
| E2   | `GET /api/posts`                               | `siteId, cursor?, kind?, limit?`                                      | `PostList {posts, cursor}` |
| E2   | `GET /api/posts/{id}`                          | —                                                                     | `Post`                   |
| E2   | `POST /api/posts`                              | `PostInput {siteId, kind, text, day?, estimateLineId?, lat?, lng?}`   | `Post`                   |
| E2   | `POST /api/posts/{id}/photos`                  | multipart (ниже)                                                      | `Post`                   |
| E2   | `POST /api/posts/{id}/comments`                | `PostCommentInput {text}`                                             | `Post`                   |
| E2   | `POST /api/posts/{id}/resolve` / `reopen`      | `PostResolveInput {note?}` / —                                        | `Post`                   |
| E2   | `DELETE /api/posts/{id}`, `/api/posts/comments/{id}` | —                                                               | `Ok`                     |
| E2   | `GET /api/posts/photos/{photoId}`              | `size=t\|full` (320 px / до 1600 px, JPEG)                            | `image/jpeg`             |
| E2   | `POST /api/voice/works`                        | multipart (ниже)                                                      | `VoiceWorks`             |
| E2   | `GET /api/machinery`                           | `from=<понедельник>&weeks=3`                                          | `MachineryBoard`         |
| E2   | `PUT /api/machinery/need`                      | `NeedInput {siteId, week, typeId\|null, quantity, days?}`             | `Ok`                     |
| E2   | `PUT /api/machinery/move`                      | `MachineMoveInput {machineId, week, toSiteId, days}`                  | `Ok`                     |
| E2   | `POST /api/feedback`                           | `FeedbackInput {kind: BUG\|IDEA, text, url, context}`                 | `Feedback {id, no, …}`   |
| E2   | `POST /api/feedback/{id}/screenshot`           | multipart (ниже)                                                      | `Feedback`               |
| E3   | `GET/POST /api/auth/view-as`                   | `ViewAsInput {managerId\|null}`                                       | `ViewAsOption[]` / `Ok`  |
| —    | `GET /api/health`                              | —                                                                     | `{status}` (проверка «сервер доступен») |

Идентификаторы — UUID (кроме `Site.code` — строка «2603»). Неверный UUID в пути → 400.

### Семантика, которую легко сломать

- `PUT /api/timesheet/cell` — **устанавливает** значение ячейки (человек × объект × день), а не
  прибавляет. `durationMinutes: 0` — удалить. Версию не передают — сервер берёт текущую.
  `startTime`/`endTime`: не передавать поле = «оставить прежнее», `null` = «убрать». Ответ
  `cell: null` — записи больше нет.
- `PUT /api/field/progress` — тоже **устанавливает** количество за день (0 — удалить).
- `PUT /api/machinery/hours` — `minutes` кратно 30; `operatorHours: true` — заодно записать часы
  оператора в табель (ответ `operatorEntry`: `created` / `none` / `exists` / текст причины).
- Ответы, которые меняют данные других экранов: после `timesheet/cell` устарели `field/day`,
  `field/week`, `field/works`; после `machinery/hours` — ещё и `field/day` (часы оператора).

## Multipart

Общее: `Content-Type: multipart/form-data; boundary=…`, собирать вручную (`Data` + boundary) или
`URLSession.upload(for:from:)`. Имя файла сервер игнорирует, формат определяет по содержимому.

| Маршрут                               | Поля                                                                                   | Ограничения                          |
| ------------------------------------- | -------------------------------------------------------------------------------------- | ------------------------------------ |
| `POST /api/posts/{id}/photos`         | файлы в поле **`photos`** (повторять поле для каждого), `image/jpeg`                   | ≤ 5 файлов, ≤ 10 МБ каждый, ≤ 50 МБ всего |
| `POST /api/voice/works`               | текстовые `siteId` (UUID), `date` (`YYYY-MM-DD`), необязательный `text` (≤ 2000); файл **`audio`** (`audio/mp4`, имя `irasas.m4a`) | ≤ 4 МБ; берётся первый файл; нужен хотя бы файл или `text` |
| `POST /api/feedback/{id}/screenshot`  | файл **`screenshot`**, `image/jpeg` (`ekranas.jpg`)                                    | ≤ 8 МБ                               |

Фото журнала — два шага: сначала `POST /api/posts` (JSON), потом фото к созданной записи.

## Фото с сессией

`GET /api/posts/photos/{photoId}?size=t|full` требует сессию **и** хотя бы одну роль; ответ
`Cache-Control: private, max-age=300`. `AsyncImage(url:)` заголовки не передаёт → свой загрузчик
(`URLRequest` с `X-Keliai-Session`, кэш в памяти + `URLCache`).

## OpenAPI → Swift

1. Скопировать контракт: `scripts/sync-openapi.sh` — `cp ../keliai-app/docs/openapi.json openapi/` и
   записать в `openapi/SOURCE` коммит `keliai-app` (`git -C ../keliai-app rev-parse HEAD`).
2. `openapi/openapi-generator-config.yaml`: `generate: [types, client]`, `accessModifier: internal`,
   по желанию `filter` по тегам/путям (только нужные телефону маршруты — меньше кода).
3. Подключить плагин `OpenAPIGenerator` к цели приложения; транспорт — `OpenAPIURLSession`;
   middleware добавляет заголовки (`X-Keliai-Session`, `X-Keliai-Client`, Basic для превью).

Что известно про текущий `openapi.json`:

- безопасность описана только как cookie `sid` → генератор не знает про заголовок; добавлять его
  в middleware (или после `docs/06`, S1);
- multipart-маршруты без `requestBody` → писать вручную;
- `operationId` вида `FieldController_day`, `TimesheetController_cell` — станут именами методов;
  при переименовании методов в API сборка приложения сломается (правило — `docs/06`, S3);
- нулевые поля описаны как `nullable: true` (OpenAPI 3.0) — генератор делает `Optional`.

Если генератор не справляется с какой-то схемой — `Codable`-структуры вручную для таблицы выше,
но **сверять имена полей с `openapi.json`**, а не с этим документом.
