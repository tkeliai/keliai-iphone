# 01. Контекст: что за система

## Компания и задача

UAB «Telšių keliai» — дорожно-строительная компания (Литва). Система «Keliai» заменяет Excel и
бумагу: объекты (дорожные объекты с кодами вроде `2603`), сметы, план работ, ежедневный учёт часов
людей и техники, факт выполненных работ, журнал объекта с фото, акты, материалы.

**Кто пользуется телефоном**: в основном **darbų vadovas (DV)** — мастер/прораб на объекте. Каждый
день он отмечает, кто сколько часов работал, какая техника сколько отработала и какие работы из
сметы выполнены. Также телефоном пользуются **projekto vadovas (PV)** и **technikos direktorius
(TD)**. Дорожные рабочие (`Employee`) в систему **не входят** — их часы вводит DV.

Физически: улица, перчатки, слабая связь, одна рука. Отсюда требования: крупные кнопки, ввод без
клавиатуры, «как вчера», голосовой ввод.

## Роли (права в системе) и должности (кто человек)

Права — `Role` в `AccessGrant` по e-mail (`docs/roles.md`):

| Роль       | Литовское название | Кто                                      |
| ---------- | ------------------ | ---------------------------------------- |
| `FOREMAN`  | Darbų vadovas      | мастер на объекте                        |
| `MANAGER`  | Projektų vadovas (до v94 — Vadovas) | PV, инженеры, офис; зарплат не видит (v94) |
| `EXECUTIVE` | Vadovybė (v94)    | DIR, DPVV, TD: всё, что MANAGER, + зарплаты |
| `ADMIN`    | Administratorius   | всё + доступы, модули (1–2 человека)     |

Есть и другие роли (v91: `DISPATCHER`, `STOREKEEPER`, `ACCOUNTANT`; v94: `PAYROLL_VIEWER` — добавочная).
`roles[]` может содержать несколько значений и **значения, которых клиент не знает** — их нужно
пропускать, а не падать при декодировании. «Руководитель» = `ADMIN`, `EXECUTIVE` или `MANAGER`.

Должность — `Manager.position` (поле `position` в `/api/auth/me`): `DIR` direktorius, `DPVV`,
`TD` technikos direktorius, `PV` projekto vadovas, `DV` darbų vadovas, `PK`, `FIN` finansai,
`SK` sąmatininkas. Должность влияет на порядок плиток на стартовом экране и на одно право:
распределять технику между объектами могут только TD / DIR / admin / руководитель без должности.

Пользователь без ролей входит, но видит только «Prieiga dar nesuteikta» (`403` на всё, кроме
`/api/auth/*`).

## Словарь (LT → RU → в коде)

| LT (в интерфейсе)        | RU                                | В API / БД                               |
| ------------------------ | --------------------------------- | ---------------------------------------- |
| Objektas                 | объект (дорожный)                 | `Site` (`code` — «2603», `id` — UUID)    |
| Sąmata, sąmatos eilutė   | смета, строка сметы               | `Estimate`, `EstimateLine`               |
| Planas                   | план работ по дням                | `planning`                               |
| Dienos faktas            | факт за день (объём работ)        | `PUT /api/field/progress`                |
| Žiniaraštis              | табель (люди × дни)               | `timesheet`, `WorkEntry`                 |
| Darbo įrašas             | запись о работе (часы)            | `WorkEntry` (DRAFT/SUBMITTED/APPROVED/RETURNED) |
| Darbininkas              | рабочий (в систему не входит)     | `Employee`                               |
| Vadovai                  | список руководителей              | `Manager`                                |
| Technika, mašina         | техника, машина                   | `machinery`, `Machine`, `MachineEntry`   |
| Poreikis, užsakymai      | потребность / заказы техники      | `machinery/need`                         |
| Objekto žurnalas, įrašas | журнал объекта, запись            | `posts`, `Post`, `PostPhoto`, `PostComment` |
| Trūkumas                 | недостаток/дефект (тип записи)    | `PostKind.DEFECT`                        |
| Pasakyti                 | голосовой ввод                    | `voice`                                  |
| Pranešti                 | сообщить об ошибке/пожелании      | `feedback`                               |
| Medžiagos                | материалы                         | `materials`                              |
| Mano objektai            | мои объекты (где я DV/PV)         | `scope=mine`                             |
| Kaip vakar               | «как вчера» (скопировать вчера)   | клиентская логика                         |
| Užrakintas mėnuo         | закрытый месяц                    | `PeriodLock`                             |

## Модули (feature flags)

Сервер собран из модулей; список включённых приходит в `GET /api/auth/mode` → `features`.
Выключенный модуль = его маршруты отвечают 404, в интерфейсе его нет. Для телефона важны:
`field` (требует `entries` + `timesheet`), `posts`, `machinery`, `voice` (требует `field` и ключ
Gemini на сервере), `materials`, `feedback`, `sites`, `planning`. На пилоте (`app-test`) сейчас
выключены `materials`, `esdz`, `payroll`, `odata`, `exports`, `periods` — приложение обязано
жить без них.

## Окружения

| Адрес                                   | Что                                                                 | Вход                     | Данные            |
| --------------------------------------- | ------------------------------------------------------------------- | ------------------------ | ----------------- |
| `http://localhost:5180` (Vite) / `:3100` (API) | локальная разработка (Windows, Docker)                          | демо-режим (`DEMO_MODE=true`) | выдуманные     |
| `https://app-dev.tkeliai.lt`            | VPS, dev-стенд                                                      | Entra ID                 | выдуманные (демо) |
| `https://<ветка>.app-dev.tkeliai.lt`    | превью git-веток на VPS (`pnpm preview push`), своя БД на ветку     | демо-режим               | выдуманные        |
| `https://app-test.tkeliai.lt`           | Azure Container Apps, **пилот** (два объекта)                      | Entra ID                 | **настоящие**     |
| (прод — не выбран)                      | будущий боевой адрес; сейчас не существует                          | Entra ID                 | —                 |

Важно для приложения: **адрес сервера должен настраиваться** (в отладочных сборках — выбор из
списка + произвольный адрес; в релизной — прод + скрытый выбор тестового). Превью веток —
лучшее место для проверки приложения вместе с изменениями сервера: на них включён демо-вход.

Демо-персоны (`POST /api/auth/demo`, только при `DEMO_MODE=true`): `manager` (PV), `foreman`
(DV), `td`, `dpvv`, `fin`, `admin` — `apps/api/src/auth/auth.service.ts`, `demoPeople`.

## Репозитории и папки

| Путь                                  | Что                                                                                   |
| ------------------------------------- | ------------------------------------------------------------------------------------- |
| `keliai-app` (отдельный репозиторий)  | основной монорепо (pnpm): `apps/api` (NestJS 11 + Fastify + Prisma 6 + PostgreSQL 17), `apps/web` (React 19 + Vite, PWA), `packages/shared` (Zod, правила). Git, ветка `main` |
| `infra` (отдельный репозиторий)       | отдельный репо: Azure Bicep + `scripts/deploy.sh` (окружение `app-test`)              |
| `iphone-app` (этот репозиторий)       | iOS-приложение и эти документы                                                        |
| `doks` (вне git)                      | анализ процессов, вопросы компании, заметки (вне git)                                 |

Деплой сервера на VPS: локальная сборка Docker-образов → `docker save | ssh … docker load` →
`docker compose up -d` (`keliai-app/docs/deployment.md`). На Azure — `infra/scripts/deploy.sh`.

## Как устроена веб-версия для телефона (то, что повторяем)

`apps/web/src/app/App.tsx` выбирает одну из двух оболочек: **AppShell** (`/`, компьютер) или
**MobileShell** (`/m`, телефон). На узком экране после входа идёт автоматический переход на `/m`.
MobileShell использует компоненты модуля `field` (`apps/web/src/features/field/*`) и свои экраны
(`apps/web/src/mobile/*`). Подробно — `docs/04-screens.md`.

PWA сейчас: только кэш статики (service worker), офлайн нет, очередь отправки нет — так решено
2026-09-16 («offline режим не нужен»). Нативное приложение по умолчанию повторяет это (онлайн),
но это стоит перепроверить с компанией (`docs/08`).
