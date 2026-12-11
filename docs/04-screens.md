# 04. Экраны: что повторить в нативном приложении

Образец — телефонная веб-версия `/m`. Полная опись с номерами строк кода — в
[`reference/mobile-web-inventory.md`](reference/mobile-web-inventory.md) (английский, по коду
`7d540bd`). Здесь — то же, переложенное на SwiftUI, с разбивкой по этапам. **Надписи — дословно
по-литовски, как в вебе.** Если `keliai-app/docs/spec.md` расходится с кодом — верен код.

## Навигация

```
Запуск
 └─ GET /api/auth/mode (публичный) ── ошибка сети → «Nepavyko pasiekti serverio.» + «Bandyti dar kartą»
     └─ токен в Keychain? ── нет → Вход
         └─ GET /api/auth/me ── 401 → Вход
             ├─ roles пусто → «Laukiama prieigos»
             └─ приложение
                 ├─ если `field` выключен → «Lauko modulis išjungtas. Naudokite kompiuterio versiją.» + Daugiau
                 ├─ первый запуск → Pradžia (плитки, без нижней панели)
                 └─ иначе → последний экран (`m.last`)
                     TabView: Žmonės · Darbai · Žurnalas* · Užsakymai* · Daugiau      (* — по features)
```

- Нижние вкладки (`TabView`), в каждой — `NavigationStack`. Подписи и порядок:
  **Žmonės** (`Users` → SF `person.2`), **Darbai** (`Hammer` → `hammer`), **Žurnalas**
  (`NotebookPen` → `square.and.pencil`, только с `posts`), **Užsakymai** (`Truck` → `truck.box`,
  только с `machinery`), **Daugiau** (`Menu` → `line.3.horizontal`).
- «Pradžia» (плитки) открывается кнопкой в левом верхнем углу каждого экрана (`LayoutGrid` →
  `square.grid.2x2`); на ней нижней панели нет.
- **Шапка дня** (`DayHeader`) — общая для Žmonės, Darbai, Žurnalas, Medžiagos: слева «Pradžia»,
  в центре `‹ Sk · 09-20 ›` (шаг 1 день; в недельном режиме 7 дней и `09-28/10-04`), год мелко
  ниже, если не сегодня — подпись «į šiandien» и касание заголовка возвращает на сегодня; справа —
  «чип» объекта (`MapPin`, «`2603` Pavadinimas» или «Objektas…») → выбор объекта.
- Общее состояние (аналог `DayProvider`): выбранная дата (при запуске — сегодня по Вильнюсу, не
  сохраняется), выбранный объект (`field.site`), вид людей (`field.view`). Держать в одном
  `@Observable`-объекте на уровне приложения.

## Этапы

| Этап | Экраны                                                                                              |
| ---- | --------------------------------------------------------------------------------------------------- |
| E1 (MVP, пилот) | Вход, «Laukiama prieigos», Pradžia, Žmonės (день, вариант «Natyvus»), Savaitė, Technika (часы машин в Žmonės), Darbai (этот объект / мои / все), Objektas, Daugiau |
| E2   | Žurnalas (лента, запись, фото, комментарии, «Pažymėti ištaisytu»), Pasakyti (голос), Užsakymai (заказы и перенос техники), Pranešti со снимком экрана |
| E3   | Medžiagos (в вебе это офисная панель — сложная; до E3 — кнопка «Atidaryti naršyklėje»), «Žiūrėti kaip», push |

Другие варианты ввода часов из веба (`chips`, `tiles`, `stepper`, `slider` — Daugiau → «Žmonių
valandų įvedimas») **не повторять**: по умолчанию и у всех — «Natyvus». Если пилот попросит —
добавить позже.

---

## Вход

- Кнопка «Prisijungti su Microsoft» → `ASWebAuthenticationSession` (`docs/06`, M1). Ошибка —
  «Microsoft prisijungimas nepavyko. Bandykite dar kartą.»
- Если `mode.demo` — плашка «DEMONSTRACINĖ APLINKA» и карточки персон: Projektų vadovas
  (`manager`), Darbų vadovas (`foreman`), Techninis direktorius (`td`), Dir. pavaduotojas veiklos
  valdymui (`dpvv`), Finansai / apskaita (`fin`), Administratorius (`admin`) →
  `POST /api/auth/native/demo`.
- Отладочная сборка: выбор сервера (список из `docs/01` + свой адрес + логин/пароль nginx для превью).
- «Laukiama prieigos»: тексты «Laukiama prieigos», кнопки «Tikrinti prieigą» (повторить
  `GET /api/auth/me`), «Atsijungti», «Prisijungti kita Microsoft paskyra».
- Плашка окружения сверху (`mode.notice`): `prototype` — красная `#dc2626` «Kūrimo aplinka —
  prototipas · duomenys išgalvoti, viskas keičiasi — niekuo čia nesiremkite»; `pilot` — янтарная
  `#fbbf24` (текст `#451a03`) «Bandomoji aplinka · pilotas: …» (текст — `notice.text`, если есть);
  превью — «Peržiūra: <branch> · <commit7> · demo duomenys». Касание плашки → «Pranešti» (E2).

## Pradžia (плитки)

- Приветствие по часам **телефона**: «Labas rytas» (до 11:00), «Laba diena» (до 18:00),
  «Labas vakaras» + имя; дата; должность · роль; кнопка объекта.
- Плитки 2 колонки (радиус 22, белые, иконка 48 pt с градиентом):

| Плитка          | Куда                    | Цвет    | Подсказка                                                    |
| --------------- | ----------------------- | ------- | ------------------------------------------------------------ |
| Žmonės          | Žmonės, вид «день»      | blue    | «N žm. · X val. šiandien» (из `field/day`)                   |
| Darbai          | Darbai                  | amber   | «Planas: N · atlikta M»                                      |
| Žurnalas        | Žurnalas (`posts`)      | rose    | «Įrašai, trūkumai, nuotraukos»                               |
| Užsakymai       | Užsakymai (`machinery`) | green   | «Technika ir žmonės: užsakyti, kas atvyks»                   |
| Medžiagos       | (`materials`)           | orange  | «Gauta, sunaudota, poreikis»                                 |
| Mano objektai   | Objektas                | violet  | «N objekt.» / «Pasirinkti objektą»                           |
| Savaitė         | Žmonės, вид «неделя»    | teal    | «Valandų lentelė Pr–Sk»                                      |

- Порядок: TD — первой «Užsakymai», PV — первой «Darbai».
- API: `GET /api/workspace?month=YYYY-MM&page=1` (берём только `.sites[]`), `GET /api/field/day`.

## Objektas (выбор объекта)

- Фильтр «Mano / Vykdomi / Visi» (`field.sites`; по умолчанию «Mano», если есть свои, иначе
  «Vykdomi» = статус ACTIVE и есть смета). Сортировка: больше записей за месяц → код.
- Строка: код (жирный, `#2f5ab0`), название, «N įr. šį mėnesį» / «įrašų šį mėnesį nėra».
- Выбор → сохранить `field.site` и вернуться туда, откуда пришли (иначе — Žmonės).
- Объект по умолчанию (если не выбран / больше не существует): мой со сметой → мой → со сметой →
  с наибольшим числом записей.
- API: тот же `GET /api/workspace` (не `/api/sites` — это другой модуль и другая форма).

## Žmonės — часы людей (E1, главный экран)

Переключатели: «Diena / Savaitė» (`field.view`) и «Šis objektas / Mano objektai»
(`field.people.scope`).

**День, этот объект** — `GET /api/field/day?siteId&date` → `FieldDay`.

- Заголовок списка: «N iš M · X val.» (+ оранжевым « · be laiko K» в режиме времени).
- Ряд «**Visiems:**» `6 7 8 9 10 0` и кнопка с часами (самый частый «от–до» или «Laikas») →
  лист «Darbo laikas visiems» → «Įrašyti visiems (N)». Пропускать: поданных/утверждённых, занятых
  на другом объекте при правиле «один объект», тех, у кого получится > 14 ч.
- Кнопка «**Kaip vakar**» (`Copy` → `doc.on.doc`): всем видимым с 0 мин и `previousMinutes > 0`
  поставить вчерашние часы (и время, если было). «Вчера» = предыдущий **рабочий** день (сервер).
- Строка человека («Natyvus»): аватар с инициалами (28 pt, `#dbe6fe`), имя, под ним
  `07:00–15:30` / «kitur 2605 · 4 val.» / «patvirtinta» / «pateikta tvirtinti» / «vakar 8 val.»;
  справа быстрая кнопка «**8 val.**» (если сейчас не 8 и лимит позволяет) и кнопка значения
  «X val.» (22 pt, жирный, фон `#eef4ff`) → лист часов.
- **Удаление**: свайп влево → «Pašalinti» (кнопка 80 pt, фон `#26478b`, не красный) или «⋯» →
  «Pašalinti». Если были часы — сначала сохранить 0, затем скрыть человека **для этого объекта
  и дня** локально (`field.hidden.<siteId>.<date>`). В SwiftUI — `List` + `.swipeActions(edge:
  .trailing)` с `.tint(Color(hex: 0x26478B))`.
- «Pridėti žmogų» (`UserPlus` → `person.badge.plus`): список `otherPeople` + скрытые, поиск;
  выбор → показать и сохранить 8 ч.
- Неактивно (только просмотр): месяц закрыт («Mėnuo užrakintas — keisti negalima.»), запись
  `SUBMITTED`/`APPROVED`, человек занят на другом объекте при `rules.oneSitePerDay`.
- Сохранение: `PUT /api/timesheet/cell` — сразу показать новое значение, при ошибке вернуть старое
  и показать `message`. После успеха — обновить `field/day`, `field/week`, `machinery/hours`
  (если оператор).

**Лист часов** (`HoursSheet`, `.sheet` + `.presentationDetents([.medium, .large])`):

- Крупно «X val.» + время; переключатель «**Laikas** | **Tik valandos**» (`field.hoursMode`,
  по умолчанию «Laikas»).
- Подсказка: «Kitur X val. · šiame objekte iki Y val.» или «Nuo kada iki kada dirbo — valandos
  apskaičiuojamos» / «Pasirinkite valandas».
- «Tik valandos»: кнопки `6 7 8 9 10 0` (сетка 3 колонки, высота 52) + горизонтальная лента
  с шагом 0,5 ч до лимита (`ScrollView(.horizontal)` + `.scrollTargetBehavior(.viewAligned)`),
  прокрученная к текущему значению.
- «Laikas» — выбор «от–до» (ниже). «Be laiko» — оставить часы, убрать время (`startTime/endTime: null`).

**Выбор времени «būgnas»** (`TimePicker.tsx`):

- Две плитки «**Pradžia**» и «**Pabaiga**» (`HH:MM`, 30 pt), активная подсвечена.
- Быстрые: начало `06:00 07:00 08:00` (после выбора — переход к концу), конец
  `15:30 16:00 16:30 17:00`, «**Dabar**» (время телефона, округлённое до 5 мин).
- Барабан: часы 0–23, минуты шагом 5 (`UIDatePicker` в режиме `.time` с `minuteInterval = 5` через
  `UIViewRepresentable`, либо два `Picker(.wheel)`).
- «Pertrauka»: `0 30 45 60 min`.
- Итог: «07:00 → 15:30 − 30 min = 8 val.»; конец ≤ начала = следующие сутки («(kitą parą)»);
  красным, если неверно или больше лимита (« · daugiau nei X val.»).
- По умолчанию: из существующей записи (перерыв = промежуток − минуты), иначе последние
  использованные (`field.lastTimes`), иначе 07:00–15:30 с перерывом 30.
- Сохранять можно, если `0 < отработано ≤ лимит`; отработано — кратно 5 мин.

**День, «Mano objektai»**: по секции на каждый мой объект («**2603** · Pavadinimas»), в каждой —
свой `field/day`; техники в этом режиме нет.

**Неделя** (`WeekGrid`) — `GET /api/field/week?siteId&from=<понедельник>`:

- Таблица люди × Pr…Sk, имена и шапка дней закреплены при прокрутке; справа сумма человека,
  внизу — число людей и часы по дням и за неделю. ‹ › — по неделе, касание даты — эта неделя.
- Ячейка → короткий лист: `6 7 8 9 10 0` и «kita…» (шаг 0,5); 0 удаляет. Статусы: закрытый день
  «Užrakinta», «Keli įrašai — keiskite per darbo įrašus», «Šią dieną dirba kitur».

**Technika** (под людьми, только «Šis objektas», модуль `machinery`) — `GET/PUT
/api/machinery/hours`:

- Заголовок «Technika» + сумма; строки как у людей (свайп «Pašalinti», «8 val.», значение),
  лимит 24 ч, минуты кратны 30.
- Кнопка оператора: «nuomotojo operatorius» / имя / «be operatoriaus» / «pasirinkti operatorių» →
  лист: «Be operatoriaus», группы «Šiandien šiame objekte» / «Kiti darbininkai», метка «nuolatinis».
- Галочка «Kartu įrašyti operatoriaus valandas žiniaraštyje» (`machine.operatorHours`, по умолчанию
  вкл). Ответ `operatorEntry`: `created` → «Operatoriaus valandos įrašytos ir žiniaraštyje.»;
  `none`/`exists` — ничего; иначе «Operatoriaus valandos neįrašytos: …».
- «+ Kita mašina» — добавить машину с 8 ч; скрытие — `machine.hidden.<siteId>.<date>`.

## Darbai — работы за день (E1)

Переключатель «Šis objektas / Mano objektai / Visi» (`field.works`; «Visi» — только MANAGER/ADMIN;
PV по умолчанию «Mano objektai»).

- «Šis objektas»: данные из `GET /api/field/day` (работы дня). Без сметы — «Objektas be sutartinės
  sąmatos — darbų sąrašo nėra.»
- «Mano objektai» / «Visi»: `GET /api/field/works?date&scope=mine|all`.
- Заголовок «Šios dienos planas» + «atlikta N iš M».
- Строка работы: номер и название строки сметы, план на день, «iš viso X / Y vnt.» (красным, если
  больше договора); **✓** (круг 44 pt; цель — недостающий объём для отстающей работы, иначе план,
  иначе последний объём; повторное касание — 0); **−/+** шагом; касание количества — ввод числа
  (десятичная запятая).
- Шаг ± — по коду `WorksList.tsx` (строки 21–26): `договорное количество / 10`, округлённое до 1,
  0,1 или 0,01; без договорного количества — 1. (В `spec.md` v3 описано иначе — верен код.)
- «Nebaigti darbai» (сворачиваемый): недостаёт = план на сегодня − сделано на сегодня.
- «Pasirinkti darbus»: лист со всеми строками сметы по разделам, поиск по номеру/названию;
  выбранные — только локально, пока не введено количество.
- «**Pasakyti**» (E2, если включён `voice` и у объекта есть смета) — см. ниже.
- Сохранение: `PUT /api/field/progress {estimateLineId, date, quantity}` (0 — удалить), сразу
  показать новое значение.

## Žurnalas — журнал объекта (E2)

- Лента: `GET /api/posts?siteId&cursor` (по 20, подгрузка при прокрутке), все записи объекта,
  новые сверху; дата в шапке **не фильтрует**, а задаёт день новой записи.
- Карточка: тип (пилюля: Pastaba `#f1f5f9/#334155`, Trūkumas `#fee2e2/#b91c1c`, Atlikta
  `#dcfce7/#15803d`, Sauga `#fef3c7/#b45309`), автор, время («šiandien 14:32» / «vakar 08:10» /
  «09-18 14:32» по Вильнюсу), текст, работа, фото (сетка 1/2/3), «Vieta žemėlapyje»
  (открыть Apple Maps / OSM по координатам), число комментариев.
- Запись (`GET /api/posts/{id}`): комментарии, строка ответа (поле-пилюля + круглая кнопка
  отправки), у `DEFECT` — «Pažymėti ištaisytu» (необязательная заметка → «Patvirtinti») /
  «Atidaryti iš naujo»; удалить — если `canDelete` (подтверждение «Pašalinti įrašą su
  nuotraukomis?»); «Pridėti nuotraukų».
- Новая запись «Naujas įrašas» (полноэкранный лист): типы «Pastaba / Trūkumas / Atlikta / Sauga»,
  текст (до 2000, подсказка «Kas nutiko objekte?»), «Darbas (neprivaloma)» — группы
  «Šiandien planuota» / «Nebaigti» / «Visi sąmatos darbai» (из `field/day`), кнопки
  «**Fotografuoti**» (камера), «**Iš galerijos**» (`PhotosPicker`, до 5), «**Vieta**»
  (CoreLocation, «vieta pridėta ±N m»), «Skelbti» / «Siunčiama…».
- Отправка в два шага: `POST /api/posts` (JSON) → `POST /api/posts/{id}/photos` (multipart, поле
  `photos`, до 5 файлов). Если фото не ушли — запись остаётся, сообщить «откройте запись и
  „Pridėti nuotraukų"».
- Просмотр фото: полный экран (`TabView(.page)`, масштаб жестом), «i / n».
- Фото грузить **с токеном** (`docs/03`): `?size=t` для сетки, `?size=full` для просмотра.

## Pasakyti — голосовой ввод (E2)

- Лист «Pasakyti, ką padarėte»: запись начинается сразу; красная кнопка «■» и таймер
  «0:42 / 1:30» (максимум 90 с); «Rašyti tekstu» → поле (до 2000) + «Atpažinti» (можно диктовать
  системной клавиатурой).
- `POST /api/voice/works` (multipart: `siteId`, `date`, `text?`, файл `audio`) → `VoiceWorks`:
  «что услышал» (`transcript`), позиции с галочкой и редактируемым количеством, цитата, «planas X»,
  «buvo įrašyta Y», «Nesusieta: …». **Сервер ничего не сохраняет.**
- «Įrašyti pažymėtus (N)» → по одному `PUT /api/field/progress` на позицию, последовательно;
  неудачные остаются в форме («Neįrašyta: N eil. …»). «Iš naujo».
- Ограничение сервера — 40 распознаваний в час на человека (429 с литовским текстом).

## Užsakymai — техника (E2)

- `GET /api/machinery?from=<понедельник этой недели>&weeks=3`.
- Переключатели: «Šis objektas» (если выбран) / «Mano» / «Visi» (только руководителям;
  `m.technika.scope`, по умолчанию «Mano»); «Ši savaitė / Kita savaitė / Po 2 sav.» (с четверга
  по умолчанию — следующая неделя).
- Текст: «Savaitė nuo MM-DD.» + для текущей недели «Šiai savaitei TD jau paskirstė — užsakyti
  nebegalima; paskirtą mašiną galite perkelti į kitą savo objektą.», иначе «Poreikį suveskite iki
  ketvirtadienio.»
- Строка потребности: тип техники (или люди), пилюля «назначено/нужно» (✓ или нехватка); касание →
  «− N +» и дни Pr…Sk (битовая маска Pr=1 … Sk=64; последний день не снять) →
  `PUT /api/machinery/need`. Текущая неделя — без изменения (кроме TD), при назначенных машинах
  количество не меняется.
- Назначенные машины под строкой; касание → «Perkelti techniką» (свой объект + дни, начиная с
  сегодня) → «Perkelti (Pr–Pn)» → `PUT /api/machinery/move`.
- «+ Užsakyti techniką» → лист «Užsakyti · 2603», касание типа = +1.

## Daugiau (E1)

- Карточка пользователя: имя, должность · роль, e-mail; значок «нет связи» (`wifi.slash`),
  если сети нет (`NWPathMonitor`).
- «Pranešti apie klaidą ar pageidavimą» (E2): лист «Klaida / Pageidavimas», текст 3–4000
  («Kas neveikia? Ką darėte, ko tikėjotės?» / «Ką norėtumėte?»), галочка «Pridėti ekrano vaizdą»,
  «Atšaukti» / «Siųsti» → `POST /api/feedback {kind, text, url, context}` → при снимке
  `POST /api/feedback/{id}/screenshot` (multipart, поле `screenshot`, JPEG) → «Ačiū! Užregistruota
  #N.» В `url` писать имя экрана приложения (например `ios:/m/zmones` — поле — любая строка 1–1000,
`packages/shared/src/feedback.ts`), в `context` — `shell: "ios"`,
  `screen`, версия приложения, модель телефона, `online`, `fieldSite`, `fieldView` (≤ 20 ключей,
  ключ ≤ 40, значение ≤ 400 символов).
- «Kompiuterio versija» → открыть `<сервер>/` в Safari (`SFSafariViewController`) — там свой
  вход (cookie браузера), токен приложения туда не передаётся.
- «Atsijungti» (в демо — «Keisti demonstracinę rolę») → `POST /api/auth/logout` + удалить токен.
- «Žiūrėti kaip (derinimas)» (E3, только `me.canViewAs`): выбор человека → `POST /api/auth/view-as`
  → перезагрузить данные; жёлтая плашка «Žiūrite kaip **Vardas** (PV) — veiksmai įrašomi jūsų
  vardu» + «Grįžti».
- Версия приложения и адрес сервера мелким шрифтом внизу.

## Medžiagos (E3)

В вебе на телефоне показывается **офисная** панель материалов объекта (`SiteMaterialsPanel`,
вкладка «Sunaudota»), десятки действий (`/api/materials/*`). На пилоте модуль выключен. До
отдельного решения — плитка открывает веб-версию в Safari.

## Сохраняемые настройки (аналог `localStorage`)

| Веб-ключ                         | В приложении (`UserDefaults`)              | Нужен в E1 |
| -------------------------------- | ------------------------------------------ | ---------- |
| `m.last`                         | последний экран                            | да         |
| `field.site`                     | выбранный объект                           | да         |
| `field.view`                     | день / неделя                              | да         |
| `field.people.scope`             | этот объект / мои                          | да         |
| `field.works`                    | этот / мои / все                           | да         |
| `field.sites`                    | фильтр объектов                            | да         |
| `field.hoursMode`                | время / только часы                        | да         |
| `field.lastTimes`                | последние «от–до–перерыв»                  | да         |
| `field.hidden.<siteId>.<date>`   | скрытые люди дня (чистить старше 30 дней)  | да         |
| `machine.hidden.<siteId>.<date>` | скрытые машины дня (чистить так же)        | да         |
| `machine.operatorHours`          | писать часы оператора                      | да         |
| `m.technika.scope`               | этот / мои / все                           | E2         |
| `ui.desktop`, `field.people`     | не нужны (одна версия, один вариант ввода) | —          |

Токен сессии — **не** в `UserDefaults`, только Keychain.

## Цвета и шрифт

Палитра — в `reference/mobile-web-inventory.md` §7. Главное: основной `#2f5ab0`, шапка
`#26478b`, фон `#f1f5f9`, текст `#1e293b`, второстепенный `#64748b`, рамки `#e2e8f0`, выделение
`#eef4ff`, ошибка `#b91c1c` на `#fef2f2`, готово `#059669`, подано `#92400e` на `#fef3c7`.
Шрифт — системный (SF Pro), цифры — моноширинные (`.monospacedDigit()`). Касательные зоны ≥ 44 pt.
Светлая тема (в вебе тёмной нет) — `UIUserInterfaceStyle = Light` до отдельного решения.
Значки — SF Symbols вместо lucide (соответствия выше; остальные подобрать по смыслу).
