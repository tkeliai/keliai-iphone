# Reference: inventory of the phone web app `/m` (as built)

Raw inventory made 2026-10-18 by reading the code of `keliai-app` at commit `7d540bd` (v38; the
working tree had uncommitted edits in `apps/web/src/features/field/FieldSheet.tsx` and
`features/planning/feature.tsx`). Line numbers drift — search by name if a line does not match.
Russian iOS-oriented summary: `../04-screens.md`. **When this file and `keliai-app/docs/spec.md`
disagree, the code (this file) wins.**

Path prefixes:
- **W/** = `keliai-app/apps/web/src/`
- **A/** = `keliai-app/apps/api/src/`
- **S/** = `keliai-app/packages/shared/src/`

Full API contract: `keliai-app/docs/openapi.json`; TypeScript types of it: `W/lib/schema.d.ts`.

---

## 0. Constraints that affect a native client

- **Login is cookie-only.**
  - Session cookie `sid`: `httpOnly`, `SameSite=Lax`, `secure` in production, `path=/` (A/auth/auth.service.ts:75-82).
  - Fixed 7 days, no sliding refresh (auth.service.ts:211; auth.controller.ts:63-66, 119).
  - Login is a browser OIDC redirect via Microsoft Entra: `GET /api/auth/login` → 302 to Entra (sets signed `oidc_flow` cookie, 600 s) → `GET /api/auth/callback` → sets `sid` → 302 to `APP_URL`, or `APP_URL/?authError=1` on failure (auth.controller.ts:90-124).
  - No token/bearer endpoint exists (see `../06-backend-changes.md`).
- **Every non-GET/HEAD/OPTIONS request must send `Origin` equal to the `APP_URL` origin**, otherwise 403 `{message:"Užklausos kilmė neleidžiama."}` (A/app.ts:126-133). URLSession does not send `Origin`.
- **Limits:**
  - JSON body limit 16384 bytes (app.ts:107).
  - Multipart: 5 files per request, 10 MB each (app.ts:121-123). Post photos ≤ 50 MB per request; voice audio ≤ 4 MB; feedback screenshot ≤ 8 MB.
  - Every response has `Cache-Control: no-store` (app.ts:127) — except photos (`private, max-age=300`).
- **Rate limits:** global 300/min per IP (app.ts:119); `voice` 40/h per user (A/voice/voice.controller.ts:30); `posts:photos` 30 per 10 min per user (A/posts/posts.controller.ts:155); `feedback:screenshot` 20 per 10 min; `auth:demo` 10/min; `auth:login`, `auth:callback` 20 per 10 min.
- **Error format:** `{statusCode, message}`; `message` can be `string[]` — the web joins with `'; '`, fallback `'Nepavyko atlikti veiksmo. Bandykite dar kartą.'` (W/lib/api.ts:15-26; A/common/http-exception.filter.ts). Prisma errors → 404 `Įrašas nerastas.`, 409 `Toks įrašas jau yra.`
- **Disabled module:** any route of a disabled feature → 404 `Modulis išjungtas.` (A/settings/feature.guard.ts). Prefix → feature: `/api/field`→field, `/api/timesheet`→timesheet, `/api/workspace`→entries, `/api/posts`→posts, `/api/machinery`→machinery, `/api/voice`→voice, `/api/feedback`→feedback, `/api/materials`→materials.

---

## 1. Route map (`/m`)

Shell: W/mobile/MobileShell.tsx — routes lines 76-99, bottom tabs lines 23-29; tab bar hidden on `/m/home` (line 101). If `field` is off: "Keliai" + "Lauko modulis išjungtas. Naudokite kompiuterio versiją." + the Daugiau screen (lines 55-62).

**Bottom tabs** (exact labels, lucide icons size 24, strokeWidth 1.8):

| # | Label | Path | Icon | Requires feature |
|---|---|---|---|---|
| 1 | **Žmonės** | `/m/zmones` | `Users` | – |
| 2 | **Darbai** | `/m/darbai` | `Hammer` | – |
| 3 | **Žurnalas** | `/m/zurnalas` | `NotebookPen` | `posts` |
| 4 | **Užsakymai** | `/m/technika` | `Truck` | `machinery` |
| 5 | **Daugiau** | `/m/daugiau` | `Menu` | – |

"Užsakymai" is also active on `/m/poreikis` (MobileShell.tsx:110; `minePaths` in mine.tsx:39).

**All routes:**

| Path | Component (file:line) | Header | What it shows |
|---|---|---|---|
| `/m` | `<Navigate>` (Shell:77) | – | Stored `m.last` (if it starts with `/m/`), else `/m/home` (Shell:42-43) |
| `/m/home` | `HomeScreen` W/mobile/home.tsx:64 | Hero, no tab bar | Greeting, date, role, site button, 2-column tiles, footer links "Daugiau" and "Kompiuterio versija" |
| `/m/zmones` | `PeopleScreen` W/mobile/screens.tsx:236 | `DayHeader` (weekly when view=week) | Segments "Diena / Savaitė" and "Šis objektas / Mano objektai"; people hours; in site scope also "Technika" machine hours (screens.tsx:284-286) |
| `/m/darbai` | `WorksScreen` screens.tsx:361 | `DayHeader` | Segment "Šis objektas / Mano objektai / Visi" ("Visi" only ADMIN/MANAGER, :305-307); works list(s) |
| `/m/zurnalas` | `JournalScreen` W/mobile/journal.tsx:12 | `DayHeader` | All posts of the selected site, newest first; the day bar does not filter, it only sets the new post's day |
| `/m/zurnalas/:id` | `PostScreen` journal.tsx:30 | "Įrašas" + back arrow (`ArrowLeft`) | `PostThread`: card, defect resolution, comments, reply bar |
| `/m/objektas` | `SiteScreen` screens.tsx:408 | `PlainHeader "Objektas"` | Site picker with filter "Mano / Vykdomi / Visi". No tab; from header chip or home |
| `/m/technika` | `MachineryScreen` W/mobile/mine.tsx:77 | `PlainHeader "Užsakymai"` | `OrdersView`: per-site needs and assignments for 3 weeks |
| `/m/poreikis` | `NeedsScreen` mine.tsx:42 | – | Old address → `/m/technika` |
| `/m/medziagos` | `MaterialsScreen` W/mobile/materials.tsx:10 | `DayHeader` | Desktop `SiteMaterialsPanel` reused, opening on "Sunaudota". No tab; home tile only |
| `/m/daugiau` | `MoreScreen` screens.tsx:492 | `PlainHeader "Daugiau"` | User card, install hint, report a problem, desktop version, logout, view-as, people-entry variant picker |
| `/m/*` | → `/m/home` | | |

**Headers:**
- **DayHeader** (W/mobile/DayHeader.tsx:8-69): `HomeButton` (`LayoutGrid` 19 px) left; ‹ date › step 1 day (7 in week mode); title `dayShort` (`"Sk · 09-20"`) or `dayRange` (`"09-28/10-04"`) with the year below; when not today a sub-label `"į šiandien"` / `" · į šią savaitę"`, tap title → today; right: site chip (`MapPin`, `"<code> <name>"` or `"Objektas…"`) → `/m/objektas` with `state.back`.
- **PlainHeader** (home.tsx:33-40): centered title, HomeButton absolutely positioned left.

**Home tiles** (home.tsx:79-153):

| Tile | Target | Tone | Notes |
|---|---|---|---|
| **Žmonės** | `/m/zmones` | blue | view=`day`. Hint `"N žm. · X val. šiandien"` / `"Valandos šiandien"` / `"Kraunama…"` |
| **Darbai** | `/m/darbai` | amber | `"Planas: N · atlikta M"` / `"Šios dienos planas"` |
| **Žurnalas** | `/m/zurnalas` | rose | only with `posts`. "Įrašai, trūkumai, nuotraukos" |
| **Užsakymai** | `/m/technika` | green | only with `machinery`. "Technika ir žmonės: užsakyti, kas atvyks" |
| **Medžiagos** | `/m/medziagos` | orange | only with `materials`. "Gauta, sunaudota, poreikis" |
| **Mano objektai** | `/m/objektas` | violet | `"N objekt."` / `"Pasirinkti objektą"` |
| **Savaitė** | `/m/zmones` | teal | view=`week`. "Valandų lentelė Pr–Sk" |

- Position-relevant tile first: TD → Užsakymai, PV → Darbai (home.tsx:155-156).
- Greeting: "Labas rytas" before 11:00, "Laba diena" before 18:00, else "Labas vakaras" — **device** local hour (home.tsx:55-58).

---

## 2. API calls per screen

- **`useCommand(invalidate)`** (W/lib/useCommand.ts:7-31): runs the mutation; on success invalidates every key in its list **plus `'audit'`** by prefix; on error stores the message → `ErrorBox`.
- **`unwrap`** (api.ts:15-26) throws on non-OK.

**Shared state** `DayProvider` (W/mobile/day.tsx:22-65): `date = today()` set once at mount, **not persisted**; `siteId` from `field.site`; `view` from `field.view`; queries `sites` = workspace for `date.slice(0,7)`, `day` = field day, `act` = field actions.

| Screen / component | Request | Params / body | Query key | Invalidates on success |
|---|---|---|---|---|
| Session (W/app/useSession.ts) | `GET /api/auth/me` | – (401 → `null`) | `['me']` (staleTime 30 s, retry false) | – |
| | `GET /api/auth/mode` | – | `['mode']` | – |
| | `POST /api/auth/logout` | – (→ 204) | – | `resetSession` |
| Login (W/features/auth/Login.tsx:89) | `POST /api/auth/demo` | `{persona: 'manager'\|'foreman'\|'td'\|'dpvv'\|'fin'\|'admin'}` | – | `resetSession` + refetch `me` |
| DayProvider, Home, SiteScreen (W/features/entries/useWorkspace.ts:6-16) | `GET /api/workspace` | `month=YYYY-MM&page=1`; only `.sites[]` used | `['workspace', month, 1, '']` | – |
| Žmonės/Darbai day, Home hints (W/features/field/useField.ts:14-21) | `GET /api/field/day` | `siteId, date` | `['field', siteId, date]` | – |
| Žmonės → Savaitė (useField.ts:22-29) | `GET /api/field/week` | `siteId, from` (must be Monday) | `['field-week', siteId, from]` | – |
| Darbai, scope mine/all (useField.ts:173-180) | `GET /api/field/works` | `date, scope=mine\|all` (`all` → 403 `Visus projektus mato vadovas.` for non-managers) | `['field-works', scope, date]` | – |
| People hours: `setHours`, `setWeekHours`, `copyPrevious`, `setAllHours` (useField.ts:45-144) | `PUT /api/timesheet/cell` | `{employeeId, siteId, workDate, durationMinutes, startTime?, endTime?, clientOperationId}` → `{cell: Cell\|null}` | optimistic patch of `['field',siteId,date]` / `['field-week',…]`, rollback on error | `field, field-week, field-works, timesheet, workspace, plan, planOverview` (+audit) (useField.ts:33-41) |
| Works ✓/±/manual, voice apply (useField.ts:145-159) | `PUT /api/field/progress` | `{estimateLineId, date, quantity}` (0 = delete; `note` not sent) | optimistic patch, **no** rollback | same as above |
| WorksAll (mine/all) (useField.ts:182-193) | `PUT /api/field/progress` | same | – | `field, field-works, plan, planOverview, workspace` |
| Žmonės → Technika, `MachineHoursList` (W/features/machinery/useMachineHours.ts:13-20) | `GET /api/machinery/hours` | `siteId, date` | `['machine-hours', siteId, date]` | – |
| (useMachineHours.ts:36-68) | `PUT /api/machinery/hours` | `{machineId, siteId, date, minutes (%30, ≤1440), operatorId?: uuid\|null, operatorHours: bool}` → `{day, operatorEntry}`; `day` written to cache | – | `machine-hours, machine-month, site-card, timesheet, field, field-week, workspace` |
| Užsakymai (W/features/machinery/useMachinery.ts:100-106) | `GET /api/machinery` | `from=<this Monday>&weeks=3` → `MachineryBoard` | `['machinery', from, 3]` | – |
| (useMachinery.ts:145-146) | `PUT /api/machinery/need` | `{siteId, week, typeId: uuid\|null (null = people), quantity, days?: bitmask}` | – | `machinery` (notice "Išsaugota.") |
| (useMachinery.ts:143-144) | `PUT /api/machinery/move` | `{machineId, week, toSiteId, days: bitmask}` | – | `machinery` (notice "Technika perkelta.") |
| Žurnalas feed (W/features/posts/usePosts.ts:16-35) | `GET /api/posts` | `siteId, cursor?, kind?` (default limit 20) → `{posts, cursor}` | infinite `['posts', siteId, '']` | – |
| PostScreen (usePosts.ts:37-43) | `GET /api/posts/{id}` | – | `['post', id]` | – |
| Composer work dropdown (W/features/posts/PostComposer.tsx:70) | `GET /api/field/day` | `siteId, day` (only if `field` on) | `['field', siteId, day]` | – |
| Post mutations (usePosts.ts:56-117) | `POST /api/posts` | `{siteId, kind, text, day, estimateLineId?, lat?, lng?}` | – | `posts, post, site-card` |
| | `POST /api/posts/{id}/photos` | multipart, field `photos` (repeated) | – | same |
| | `DELETE /api/posts/{id}` | – | – | same |
| | `POST /api/posts/{id}/comments` | `{text}` | – | same |
| | `DELETE /api/posts/comments/{id}` | – | – | same |
| | `POST /api/posts/{id}/resolve` | `{note?}` | – | same |
| | `POST /api/posts/{id}/reopen` | – | – | same |
| | (`DELETE /api/posts/photos/{photoId}`) | defined, not used in UI | – | – |
| Images | `GET /api/posts/photos/{photoId}?size=t\|full` | `t` = 320 px, `full` ≤ 1600 px; JPEG; needs session | – | – |
| Voice (W/features/voice/VoiceSheet.tsx:11-26) | `POST /api/voice/works` | multipart: `siteId`, `date`, `text?`, file `audio` (filename `irasas`) → `VoiceWorks`. **Saves nothing** | – | – |
| Feedback (W/features/feedback/FeedbackDialog.tsx:98-111, 227-240) | `POST /api/feedback` | `{kind:'BUG'\|'IDEA', text (3–4000), url, context}` → `{id, no,…}` | – | `feedback` |
| | `POST /api/feedback/{id}/screenshot` | multipart, field `screenshot`, filename `ekranas.jpg` | – | – |
| View-as (W/components/ViewAs.tsx:8-16, 55-59) | `GET /api/auth/view-as` | → `[{id, name, position}]` | `['view-as']` (only if `me.canViewAs`) | – |
| | `POST /api/auth/view-as` | `{managerId: uuid\|null}`, then full reload | – | – |
| Medžiagos (W/features/materials/useMaterials.ts) | `GET /api/materials/site` | `siteId, month` | `['materials','site',siteId,month]` | – |
| | `GET /api/materials/catalog` | – | `['materials','catalog']` | – |
| | `GET /api/materials/writeoffs/{id}` | – | `['materials','writeoff',id]` | – |
| Materials mutations (useMaterials.ts:82-194) | `PUT /api/materials/usage` | `{id?, version?, siteId, date, materialId, quantity (0 = delete), kind, estimateLineId?, toSiteId?, note?}` | – | `materials, site-card` |
| | `POST\|PUT /api/materials/deliveries[/{id}]`, `DELETE …/deliveries/{id}` | | – | same |
| | `POST\|PUT /api/materials/orders[/{id}]`; `POST …/orders/{id}/place\|cancel\|close\|quotes`; `POST …/orders/{id}/quotes/{quoteId}/choose` (`{version}`) | | – | same |
| | `POST /api/materials/writeoffs`; `POST …/writeoffs/{id}/refresh\|transition`; `DELETE …/writeoffs/{id}` | | – | same |
| | `POST /api/materials/catalog/materials` | quick-create in the material picker (MaterialsDialogs.tsx:91) | – | same |

**Screen notes:**
- **DayScreen wrapper** (screens.tsx:34-69): `Loading` while `sites.isPending` or day pending. No site: "Objektų nėra. Kreipkitės į vadovą." Locked day: "Mėnuo užrakintas — keisti negalima." Error branch renders **no** DayHeader.
- **Žmonės → "Mano objektai"** (screens.tsx:177-206, 255-277): one `useFieldDay` + one `useFieldActions` per site with `mine === true`, each with section header `"<b>code</b> · name"`. No Technika in this scope.
- **Darbai, scope `site`** (screens.tsx:381-399): voice only if `d.estimateId`. Without estimate: "Objektas be sutartinės sąmatos — darbų sąrašo nėra."
- **SiteScreen** (screens.tsx:408-491): default filter = stored `field.sites`, else `mano` if any site is mine, else `vykdomi` (ACTIVE and has estimate). Sorted by `entries` desc, then `code`. Sub-label `"N įr. šį mėnesį"` / `"įrašų šį mėnesį nėra"`. Tap → set site, go to `state.back` if it is a `/m/*` path other than `/m/objektas`, else `/m/zmones`.
- **Default site** (day.tsx:29-41): mine with estimate → mine → has estimate → most entries.
- `GET /api/sites` has another shape (`SitesList`) and belongs to `sites`; mirror `/api/workspace`.

---

## 3. Non-trivial interactions

### Swipe-to-remove row — W/features/field/SwipeRow.tsx
- Direction decided after 10 px; if |dy| > 10 → cancelled, page scrolls. Horizontal → captures pointer, suppresses following click (lines 63-97).
- Offset clamped −80…0 px; release: open if delta ≤ −64; open row closes if delta ≥ 64 (line 34). Translate −80 px when open, 180 ms ease-out (W/features/field/field.css:449).
- Trailing `⋯` (`MoreHorizontal` 18) toggles open state (lines 100-109).
- Action "Pašalinti": 80 px wide, white 12 px bold on **#26478b** (dark blue, not red) (field.css:431-436, 501-509).
- `off` (busy/locked/blocked) disables swiping; locked rows #f1f5f9 background. Opening the hours sheet closes an open swipe.

**What "remove" does:**
- People (W/features/field/PeopleList.tsx:135-143): if minutes > 0, first `setHours(0)` (deletes the entry), then add employee to local hidden list `field.hidden.<siteId>.<date>`. "Pridėti žmogų" lists `otherPeople` + hidden; picking someone un-hides and saves 8 h (screens.tsx:172).
- Machines (W/features/machinery/MachineHoursList.tsx:83-86): if hours exist, save 0 first; hide under `machine.hidden.<siteId>.<date>`. "+ Kita mašina" adds a machine with 480 min. A machine with hours is always shown even if hidden.

### People hours row, "native" variant — W/features/field/NativePersonRow.tsx
- 28 px avatar with initials, name. Sub-lines: `startTime–endTime`; `"kitur <codes> · X val."`; `"patvirtinta"` / `"pateikta tvirtinti"` when locked, else `"vakar X val."`.
- **"8 val."** quick button: shown when minutes ≠ 480; disabled when remaining daily max < 480 (lines 73-83).
- Value button `"X val."` opens `HoursSheet` (lines 84-96).
- Daily max = `840 − elsewhereMinutes` (line 26). `blocked` = `oneSitePerDay && elsewhere.length > 0` (line 24).

### Hours sheet — W/features/field/HoursSheet.tsx
- Modal bottom sheet, top radius 22, max height 85dvh, "Uždaryti".
- Big value `"X val."` + times.
- Segment **"Laikas" | "Tik valandos"** stored in `field.hoursMode`, default `'time'` (lines 8-11, 93-106); only when `times` prop is passed (people, day view).
- Hint: `"Kitur X val. · šiame objekte iki Y val."` / `"Nuo kada iki kada dirbo — valandos apskaičiuojamos"` / `"Pasirinkite valandas"`. Disabled: "Keisti negalima."
- **Hours mode:** presets `6 7 8 9 10 0` + "val.", 3-column grid (line 130). Native: horizontal snap rail, 30-min steps from 0 to the limit, auto-scrolled to the value (lines 146-158). Non-native: "kita…" number form validating `%30` (lines 163-202).
- **Time mode:** `TimeRangePicker`. "Be laiko" → `onSave(minutes, null)` keeps hours, clears times (line 125).
- Week grid uses `HoursSheet` without `native` and without times (W/features/field/WeekGrid.tsx:114-130).

### Drum time picker "būgnas" — W/features/field/TimePicker.tsx
- Tiles **"Pradžia"** / **"Pabaiga"**, `HH:MM` 30 px; active highlighted.
- Chips: start `06:00 07:00 08:00` (choosing one switches to end, lines 179-183); end `15:30 16:00 16:30 17:00`; **"Dabar"** = device local time rounded to 5 min (lines 151-154).
- Wheels: hours 0–23, minutes in 5-min steps; item 40 px; column 200 px with scroll-snap; value picked 90 ms after scroll stops; tap picks immediately; ↑/↓ keys (lines 22-92).
- `Pertrauka` chips `0 30 45 60 min` (+ current if different).
- Result line `"07:00 → 15:30 (kitą parą) − 30 min = 8 val."`, red when invalid, `" · daugiau nei X val."` over limit.
- **Night shift:** end ≤ start = next day (`spanMinutes`, S/payroll.ts:108).
- Defaults: from existing times (`pause = span − minutes`); else stored `field.lastTimes` (`{start,end,pause}` minutes); else 07:00–15:30, 30 min break (lines 95-107, 132-140).
- Save valid when `0 < worked ≤ max`; stores `field.lastTimes`; `onSave(worked, {startTime, endTime})` (lines 240-250).
- `worked` is a 5-min multiple (not 30). Server accepts any integer minutes for people and requires duration ≤ span (A/entries/entries.service.ts:44-64).

### "Kaip vakar"
- Button `Copy` "Kaip vakar" (PeopleList.tsx:161-169), enabled when a visible person has 0 min and `previousMinutes > 0`.
- `copyPrevious` (useField.ts:120-131): `setHours(previousMinutes, previous start/end if both)` **sequentially**, one PUT per person.
- Native filter (screens.tsx:149-159): status null/DRAFT/RETURNED, not blocked by one-site rule, `previousMinutes + elsewhereMinutes ≤ 840`.
- "Previous" = **previous workday, skipping weekends** (A/field/field.service.ts:40-44).

### Hours for the whole brigade
- **"Visiems:"** row: `6 7 8 9 10 0` + `Clock` button labelled with the most common `start–end` among visible people, or **"Laikas"** (PeopleList.tsx:184-215).
- Clock → sheet "Darbo laikas visiems" (hint "Visiems šios dienos žmonėms (be pateiktų tvirtinti) — valandos apskaičiuojamos iš laiko."), save label `"Įrašyti visiems (N)"` (lines 216-233).
- `setAllHours` skips locked people, sequential PUT per person (useField.ts:136-144). Native skips one-site-blocked and `m + elsewhere > 840` (screens.tsx:160-171).
- Header counter `"N iš M · X val."` + orange `" · be laiko K"` in time mode (PeopleList.tsx:127-158).

### Other people-entry variants
Daugiau → "Žmonių valandų įvedimas" (PeopleList.tsx:14-24). **Default is `native`** (screens.tsx:240, 502).

| Variant | Title | Behaviour |
|---|---|---|
| `chips` | Greiti mygtukai | 6/7/8/9/10 + "kita…" (decimal, comma allowed, 0–14) |
| `tiles` | Plytelės | tap cycles 0→8→9→10 |
| `stepper` | Skaitiklis | ±60 min; tap value +30 min (or 8 h when empty) |
| `slider` | Slankiklis | 0–14 h step 0.5, sent on release, ticks at 8 and 10 |
| `native` | Natyvus | swipe rows (above) |

### Works list — W/features/field/WorksList.tsx
- Header "Šios dienos planas" + `"atlikta N iš M"`.
- Step (lines 21-26) = contractQty / 10 rounded to 1, 0.1 or 0.01; 1 without contract qty.
- ✓ target (lines 170-178): missing qty for a "behind" work, else plannedQty, else lastQty; tap sets target (or 0 if already done); no target → manual input.
- ± by step; tap quantity → decimal input (comma). `"iš viso X / Y unit"` red when over contract.
- **"Nebaigti darbai"** (collapsible, lines 277-315): `missing = plannedToDateQty − doneToDateQty`.
- **"Pasirinkti darbus"** sheet: grouped by estimate section, search by number or name; selected extras are local UI state until a quantity is entered.

### Voice input "Pasakyti" — W/features/voice/*
- Recording (useRecorder.ts): secure context + `getUserMedia` + `MediaRecorder` (lines 5-9); MIME preference `audio/webm;codecs=opus` → `audio/webm` → `audio/mp4` → `audio/ogg;codecs=opus` (line 4); `audioBitsPerSecond: 32000`; auto-stop at **90 s** (`voiceMaxSeconds`, S/voice.ts:10).
- Sheet "Pasakyti, ką padarėte" (VoiceSheet.tsx): starts recording when opened (lines 81-88); red square stop with clock `m:ss / 1:30`; "Rašyti tekstu" → textarea (max 2000) + "Atpažinti"; result: transcript, items with checkbox + editable qty, quote, `"planas X"`, `"buvo įrašyta Y"`, "Nesusieta: …"; **"Įrašyti pažymėtus (N)"** → one `PUT /api/field/progress` per item, sequential; failed rows stay with `"Neįrašyta: N eil. …"`; "Iš naujo".
- Server (A/voice/voice.controller.ts): takes the **first** file part of any field name; MIME before `;`, lowercased, one of `audio/webm, audio/ogg, audio/mp4, audio/aac, audio/mpeg, audio/wav, audio/x-m4a` (S/voice.ts:13-21); ≤ 4 MB. Neither audio nor text → 400 "Nėra nei įrašo, nei teksto."; site without estimate → 409.

### Journal photos
- Composer (PostComposer.tsx), full-screen sheet "Naujas įrašas": kind pills **Pastaba / Trūkumas / Atlikta / Sauga** (`NOTE/DEFECT/DONE/SAFETY`; W/features/posts/kinds.ts:5-11); textarea max 2000, placeholder "Kas nutiko objekte?"; optional "Darbas (neprivaloma)" with groups "Šiandien planuota" / "Nebaigti" / "Visi sąmatos darbai"; **"Fotografuoti"**, **"Iš galerijos"** (multiple), **"Vieta"**; ≤ **5** photos, 84 px previews with ✕; submit "Skelbti" / "Siunčiama…".
- Client resize (W/lib/images.ts:6-25): EXIF orientation, longest edge ≤ **2000 px**, JPEG **0.82**, `*.jpg`; original sent if not smaller or on failure.
- Two-step upload (usePosts.ts:64-78, 121-135): `POST /api/posts` (JSON) → `POST /api/posts/{id}/photos` with **`photos`** repeated. If step 2 fails, the post stays and the user is told to open it and use "Pridėti nuotraukų".
- Server: names ignored; ≤ 5 × 10 MB, ≤ 50 MB; EXIF rotation, 1600 px JPEG + 320 px thumbnail (A/posts/posts.service.ts:310-311).
- Only author or manager can add photos (`post.canDelete` is the client gate, PostThread.tsx:42-66).

### Location and map
- **No Leaflet under `/m`** (desktop only).
- Composer location: `getCurrentPosition` high accuracy, 10 s timeout, 6 decimals; `"vieta pridėta ±N m"` (PostComposer.tsx:15-40).
- Post card "Vieta žemėlapyje" → `https://www.openstreetmap.org/?mlat=…&mlon=…#map=17/…` (kinds.ts:14-15).

### Photo viewer — W/features/posts/PhotoViewer.tsx
Full screen on rgba(2,6,23,.92); swipe > 40 px; arrows; counter "i / n".

### Feedback "Pranešti"
- Entry points: top environment banner (only `mode.prototype`) — `url = pathname + search` and **screenshot in background** (FeedbackDialog.tsx:40-48); Daugiau → "Pranešti apie klaidą ar pageidavimą" — `url = storage['m.work']`, **no screenshot** (screens.tsx:540).
- Screenshot (W/features/feedback/capture.ts:20-58): `modern-screenshot`, scale 1, white bg, 4 s timeout, skips dialog and map tiles, viewport crop, JPEG 0.85. Natively: snapshot of the current window.
- Dialog: "Pranešti apie klaidą ar pageidavimą"; segment **"Klaida" / "Pageidavimas"** (`Bug`/`Lightbulb`); text 3–4000, labels "Kas neveikia? Ką darėte, ko tikėjotės?" / "Ką norėtumėte?"; checkbox "Pridėti ekrano vaizdą"; "Atšaukti" / "Siųsti"; success "Ačiū! Užregistruota #N."; closes on navigation (lines 88-92).
- `context` (capture.ts:61-84): `shell`, `screen`, `viewport`, `dpr`, `standalone`, `online`, `userAgent` (≤ 400), `fieldSite`, `fieldView`. Server: ≤ 20 keys, key ≤ 40, value ≤ 400.

### Not present on mobile web
- Pull-to-refresh: none (`overscroll-behavior: none`, W/mobile/mobile.css:13).
- Refresh: `refetchOnWindowFocus: true`, `staleTime: 10000`, `retry: 1` (W/main.tsx:6-8) + invalidation after mutations; no polling.
- Offline: no queue/persistence; `navigator.onLine` → red `WifiOff` in Daugiau (useSession.ts:25-37; screens.tsx:517); rollback only for `setHours`/`setWeekHours`; voice/feedback show "Nėra ryšio." on network failure.
- Update prompt (PWA): "Yra nauja versija. Prieš atnaujindami išsaugokite pradėtą įrašą." "Atnaujinti" / "Vėliau" (W/app/UpdatePrompt.tsx). No API version endpoint.
- Install hint (Daugiau, not standalone): "Įdiegti kaip programėlę: „Bendrinti" → „Pridėti į pradžios ekraną"." — not applicable natively.

### Dates; "today"
- No month picker; ±1 day (±7 in week view); tap title → today.
- Month = `date.slice(0,7)`.
- `today()` = `Intl.DateTimeFormat('sv-SE',{timeZone:'Europe/Vilnius'})` → `YYYY-MM-DD` (S/period.ts:2-21). Date arithmetic in UTC (`addDays`, S/planning.ts:45). Week starts Monday (`fieldWeekStart`, S/field.ts:25-27).
- Date fixed at mount → no midnight rollover (header then shows "į šiandien").
- Vilnius weekday Mon=0…Sun=6 from `today()` (mine.tsx:30). Greeting and "Dabar" use the device clock.
- Formats (W/lib/format.ts): `hours(m)` lt-LT max 1 decimal "7,5"; `md` "09-28"; `dayShort` "Sk · 09-20" with `['Sk','Pr','An','Tr','Kt','Pn','Št']` by UTC day; `dayTitle` "Antradienis, 09-29"; `dayRange` "10-05/11", "09-28/10-04"; `postTime` "šiandien 14:32" / "vakar 08:10" / "09-18 14:32" in Vilnius time (kinds.ts:17-35).

### Užsakymai — mine.tsx
- Segments: sites "Šis objektas" (if a site is selected) / "Mano" / "Visi" (managers), default `mine`; week "Ši savaitė" / "Kita savaitė" / "Po 2 sav.", default next week from **Thursday** on (line 98).
- Text: "Savaitė nuo MM-DD." + for the current week "Šiai savaitei TD jau paskirstė — užsakyti nebegalima; paskirtą mašiną galite perkelti į kitą savo objektą.", else "Poreikį suveskite iki ketvirtadienio."
- Need rows (lines 447-566): tap → "− N +" stepper + day toggles Pr…Sk (bitmask; last day cannot be switched off); pill `assigned/quantity` ok (✓) or short; assigned machines listed below; tap one → "Perkelti techniką" (target site + day toggles from today) → "Perkelti (Pr–Pn)".
- "+ Užsakyti techniką" → sheet "Užsakyti · CODE", tap a type = +1.
- Day bitmask Pr=1, An=2 … Sk=64; work week 0b0011111 (S/machinery.ts:126-140).

### Machine hours under Žmonės — MachineHoursList.tsx
- Header `Truck` "Technika" + total; same swipe rows, "8 val." / value buttons, 24 h limit.
- Operator button: "nuomotojo operatorius" / operator name / "be operatoriaus" / "pasirinkti operatorių". Sheet: "Be operatoriaus", groups "Šiandien šiame objekte" / "Kiti darbininkai", tag "nuolatinis"; a choice before hours exist is kept locally until hours are saved.
- Checkbox **"Kartu įrašyti operatoriaus valandas žiniaraštyje"** → `operatorHours`, stored `machine.operatorHours`.
- `operatorEntry`: `created` → "Operatoriaus valandos įrašytos ir žiniaraštyje."; `none`/`exists` → nothing; else `"Operatoriaus valandos neįrašytos: <value>"`.

---

## 4. Session and auth in the web client

- **Gate** (W/app/App.tsx:20-83): loading `me`/`mode` → error "Nepavyko pasiekti serverio." + retry → `me === null` → `Login` → `roles.length === 0` → `PendingAccess` → app. Phone width (≤ 767 px) on `/` → `/m` unless `ui.desktop === '1'`.
- **Microsoft login:** `<a href="/api/auth/login">` "Prisijungti su Microsoft"; `?authError=1` → "Microsoft prisijungimas nepavyko. Bandykite dar kartą." (Login.tsx:80-84, 166-171).
- **Demo login** (`mode.demo`): pill "DEMONSTRACINĖ APLINKA", persona cards Projektų vadovas, Darbų vadovas, Techninis direktorius, Dir. pavaduotojas veiklos valdymui, Finansai / apskaita, Administratorius (Login.tsx:23-65) → `POST /api/auth/demo` → `/m`.
- **`/api/auth/me` → `Me`:** `{id, email, name, roles, crewId, position, viewAs?, canViewAs?}` (schema.d.ts:1918-1931). Role labels Administratorius / Vadovas / Darbų vadovas (W/app/session.tsx:30-34); position labels S/machinery.ts:11-20; `whoLabel` = `"Position · Roles"`. PV → Darbai default "Mano objektai"; TD/PV tile order. "Manager" = ADMIN or MANAGER.
- **`/api/auth/mode` → `Mode`:** `{demo, prototype, notice: {kind:'prototype'|'pilot', text|null}|null, preview: {branch, commit}|null, features, rules: {oneSitePerDay}}` (schema.d.ts:1942-1958). Banner (W/components/shared.tsx:16-68): `prototype` red #dc2626 "Kūrimo aplinka — prototipas · duomenys išgalvoti, viskas keičiasi — niekuo čia nesiremkite"; `pilot` amber #fbbf24 / #451a03 "Bandomoji aplinka · pilotas: duomenys dubliuojami …"; preview "Peržiūra: <branch> · <commit7> · demo duomenys"; on mobile the banner is a button with " · pranešti apie klaidą".
- **401:** any 401 except `/auth/me` → `session-expired` → drop queries except `me`/`mode`, `me = null` → Login (api.ts:9-14; useSession.ts:5-8, 27-31).
- **403:** no global handler, shown in `ErrorBox`. No roles → 403 "Prieiga dar nesuteikta." except `/api/auth/*` (A/auth/session.guard.ts:21-22); PendingAccess: "Laukiama prieigos", "Tikrinti prieigą", "Atsijungti", "Prisijungti kita Microsoft paskyra".
- **Logout:** go to `/m`, `POST /api/auth/logout`, `resetSession` (App.tsx:74-77; useSession.ts:39-48); error "Nepavyko atsijungti. Bandykite dar kartą."; demo: button **"Keisti demonstracinę rolę"** (screens.tsx:557-562).
- **"Žiūrėti kaip":** only `me.canViewAs`; Daugiau `ViewAsPicker` "Žiūrėti kaip (derinimas)", select "— aš pats —" + people (`name · position`) → `POST /api/auth/view-as` + reload; yellow banner "Žiūrite kaip **Name** (Position) — veiksmai įrašomi jūsų vardu" + "Grįžti" (ViewAs.tsx:19-48).

---

## 5. Local storage keys (W/lib/storage.ts)

| Key | Values | Where | Purpose |
|---|---|---|---|
| `ui.desktop` | `'1'` / `''` | App.tsx:11; home.tsx:209; screens.tsx:550 | prefer desktop version |
| `m.last` | `/m/...` | MobileShell.tsx:42-46 | last screen → start screen |
| `m.work` | `/m/...` | MobileShell.tsx:48-49 | last work screen → feedback URL |
| `field.site` | siteId | day.tsx:27, 56 | selected site |
| `field.view` | `day`/`week` | day.tsx:24, 49 | people view |
| `field.people` | `chips/tiles/stepper/slider/native` | screens.tsx:239, 500, 576 | entry variant, default `native` |
| `field.people.scope` | `site`/`mine` | screens.tsx:241-246 | Žmonės scope |
| `field.works` | `site`/`mine`/`all` | screens.tsx:365-373 | Darbai scope; PV → `mine`, others `site`; `all` managers only |
| `field.sites` | `mano`/`vykdomi`/`visi` | screens.tsx:426-456 | site list filter |
| `field.hoursMode` | `time`/`hours` | HoursSheet.tsx:9-11 | default `time` |
| `field.lastTimes` | JSON `{start,end,pause}` minutes | TimePicker.tsx:13, 95-107, 245 | last used times |
| `field.hidden.<siteId>.<date>` | JSON `string[]` | PeopleList.tsx:30-42, 106-110 | people removed from that day (never cleaned up) |
| `machine.hidden.<siteId>.<date>` | JSON `string[]` | MachineHoursList.tsx:33-38 | machines hidden that day |
| `machine.operatorHours` | `'0'`/`'1'` | MachineHoursList.tsx:32, 181 | also write operator hours (default on) |
| `m.technika.scope` | `site`/`mine`/`all` | mine.tsx:99-108 | Užsakymai scope, default `mine` |
| `materials.section` | section id | SiteMaterialsPanel.tsx:82-89 | mobile always opens on `usage` |

---

## 6. Business rules in the phone flow

- **14 h per person per day across all sites** (`maxDayMinutes = 840`, S/entries.ts:7). Client max = `840 − elsewhereMinutes`. Server: "Per dieną daugiau nei 14 val. negalima (kitur jau X val.)" (entries.service.ts:111-131).
- **24 h per machine per day**, minutes multiple of 30, machine must be WORKING: "…per dieną daugiau nei 24 val. negalima…", "…mašina remonte/nurašyta…" (S/machinery.ts:70, 86-91; A/machinery/machinery.service.ts:746-759).
- **One site per day** (`mode.rules.oneSitePerDay`): people with entries elsewhere disabled; week cell "Šią dieną dirba kitur"; server "Darbininkas šią dieną jau įrašytas objekte CODE." (entries.service.ts:136-157).
- **Locked month:** `FieldDay.locked` → "Mėnuo užrakintas — keisti negalima."; `FieldWeek.locked[]` per day ("Užrakinta"); server 409 "Laikotarpis užrakintas. Įrašų keisti negalima." (A/periods/periods.service.ts:14-18). Inconsistencies: Darbai site scope not disabled when locked (screens.tsx:389) while WorksAll is (line 353); server `setProgress` has no period-lock check (field.service.ts:346-398).
- **Entry status:** `null`/`DRAFT`/`RETURNED` editable; `SUBMITTED` "pateikta tvirtinti"; `APPROVED` "patvirtinta"; week cell `MULTIPLE` "Keli įrašai — keiskite per darbo įrašus" (WeekGrid.tsx:9-17); server 409 "Langelis jau pateiktas tvirtinti. Keiskite per darbo įrašus." / "Šią dieną yra keli įrašai…" (A/timesheet/timesheet.service.ts:90-93). Labels Juodraštis / Laukia tvirtinimo / Patvirtinta / Grąžinta (shared.tsx:69-74).
- **`PUT /api/timesheet/cell`:** `0` deletes; no version sent — server uses current version, may 409 "Įrašo keisti nebegalima. Atnaujinkite sąrašą." (timesheet.service.ts:94-113; entries.service.ts:281). Times omitted → kept if fit, else dropped; `null` → cleared; both or neither else 400 "Nurodykite ir darbo pradžią, ir pabaigą."; duration ≤ span else "Dirbta ilgiau nei tarp pradžios ir pabaigos." (entries.service.ts:44-64).
- **`clientOperationId`:** web makes a new UUID per PUT (useField.ts:68, 111); same id + same fields → existing entry, same id + different fields → 409 "Operacijos identifikatorius jau panaudotas." (entries.service.ts:239-254). Native: **reuse the id when retrying the same operation**.
- **Progress:** `0` deletes; 409 before an "OPENING" cut-over "Iki D atlikti darbai perkelti iš ankstesnės apskaitos…"; 409 for non-managers before a measured correction (field.service.ts:363-382).
- **Machinery needs:** non-TD cannot set needs for the current week or earlier: 403 "Šiai savaitei užsakyti nebegalima — kreipkitės į TD." (machinery.service.ts:495-498); client: current week not editable, qty fixed once machines assigned (mine.tsx:252, 270). Move limited to own sites unless `board.canAssign`, from today on: "…praėjusios dienos nekeičiamos." (machinery.service.ts:419-426; mine.tsx:228, 361-366).
- **Posts:** `canDelete`, `canResolve` from server; only `DEFECT` resolvable: "Pažymėti ištaisytu" → optional note → "Patvirtinti"; "Atidaryti iš naujo"; deleting others' = manager only; confirm "Pašalinti įrašą su nuotraukomis?".
- **Who appears in Žmonės:** worked on this site in the last 14 days or already recorded today; other active people → `otherPeople` for "Pridėti žmogų" (field.service.ts:50-66).
- **Materials versions:** orders, deliveries, usage, cancel/close/choose need `version`; stale → 409 (S/materials.ts:121-124, 183-184, 201-202, 210).

---

## 7. Visual design

**Palette** (W/styles.css:2-30; mobile.css; field.css):

| Role | Color |
|---|---|
| Primary | `#2f5ab0` |
| Header / dark blue | `#26478b` |
| Home hero gradient | `#1e3a8a` → `#26478b` (blue/teal radial highlights), below `#eef4ff` → `#f4f7fb` |
| App background | `#f1f5f9` |
| Text | `#1e293b` / `#0f172a` |
| Muted text | `#64748b` |
| Borders | `#e2e8f0`; inputs `#cbd5e1`; native lists `#dbe3ef` |
| Accent / selected bg | `#eef4ff` |
| Avatar bg | `#dbe6fe` |
| Light text on blue | `#bfd3fe`, `#c7d7fe`, `#93b4fb` |
| Focus ring | `#3b6fd4` |
| Error | `#b91c1c` on `#fef2f2` |
| Success / done | `#059669`; approved `#047857` on `#ecfdf5` |
| Submitted | `#92400e` on `#fef3c7` |
| Warning (no time) | `#b45309` |

**Font:** `'Segoe UI', Inter, system-ui` (styles.css:3) → SF Pro on iOS; tabular figures for numbers.

**Shell:** top bar 44 px + safe area, #26478b, white; title 15/700; date title 14/700 with 10 px sub-label #bfd3fe. Site chip pill 32 px, bg #ffffff1f, border #ffffff44. Home button 40 px, radius 10, rgba(255,255,255,.12). Tab bar 56 px + safe area, white, top border #e2e8f0; labels 10/600, inactive #64748b, active #2f5ab0, pressed bg #eef4ff. Max content width 720 px; padding 10, gap 10.

**Components:**
- **Home tiles:** 2 columns, gap 12, min height 132, radius 22, white, shadow `0 1px 2px rgba(15,23,42,.06), 0 10px 24px rgba(30,58,138,.1)`; icon box 48 px radius 15 with gradient (mobile.css:376-396): blue #3b82f6→#1d4ed8, amber #fbbf24→#ea580c, rose #fb7185→#db2777, green #34d399→#059669, violet #a78bfa→#6d28d9, teal #2dd4bf→#0e7490, orange #fb923c→#c2410c. Entry animation 360 ms, 45 ms stagger; pressed scale 0.97. Greeting 26/700; logo box 38 px white radius 12.
- **Lists:** white, radius 12, border #e2e8f0; rows ≥ 52 px, 14 px text, pressed #eef4ff; site code 700 #2f5ab0.
- **Segmented control:** bg #e2e8f0, radius 9, padding 3; buttons 38 px (44 in field views), 12/550; active white, #2f5ab0, small shadow (styles.css:615-636).
- **Sheets:** FieldSheet full screen (480 px centered dialog ≥ 640 px), title 15/700 + primary "Atlikta". HoursSheet bottom sheet radius 22, backdrop #0f172a66. Preset buttons 52 px, radius 12, #eef4ff / #2f5ab0, 20/600; pressed filled #2f5ab0.
- **Native person row:** min height 76; value button 22/700 on #eef4ff radius 12; "8 val." chip 12/600 on #eef4ff.
- **Drum wheel:** 200 px, rows 40 px, center band #eef4ff radius 10, white fades; items 22 px #94a3b8, selected #0f172a 650 (field.css:813-881).
- **Works:** ✓ 44 px circle, filled #059669 when done; steppers 44 px radius 8; quantity field dashed border.
- **Posts** (W/features/posts/posts.css): card radius 12; "Naujas įrašas" 48 px #2f5ab0. Kind pills: NOTE #f1f5f9/#334155, DEFECT #fee2e2/#b91c1c, DONE #dcfce7/#15803d, SAFETY #fef3c7/#b45309. Defect badge open #b91c1c on #fee2e2, fixed #166534 on #dcfce7. Photo grid 1/2/3 columns, 16:10 single, 4:3 otherwise. Reply bar pill input + 44 px primary send.
- **Voice:** mic 84 px circle #2f5ab0 + shadow; stop #dc2626 with 10 px ring; blinking red dot (W/features/voice/voice.css).
- **Banners:** environment red #dc2626 / amber #fbbf24; view-as #fef9c3 / #713f12.
- Touch targets ≥ 44 px. App: name "Keliai", theme #26478b, icons `apps/web/public/icons/icon-192.png`, `icon-512.png`; logo lucide `Road`.

**Lucide icons:** tabs `Users`, `Hammer`, `NotebookPen`, `Truck`, `Menu`; home `LayoutGrid`, `Road`, `MapPin`, `ChevronRight`, `CalendarRange`, `Package`, `Monitor`; header `ChevronLeft`, `ChevronRight`, `MapPin`; people `Copy`, `UserPlus`, `Clock`, `X`, `Search`, `Check`, `Minus`, `Plus`, `MoreHorizontal`; works `Mic`, `ClipboardList`, `ChevronDown`, `ChevronRight`; posts `Plus`, `Camera`, `Images`, `Hammer`, `Trash2`, `MessageSquare`, `CheckCircle2`, `RotateCcw`, `Send`, `ArrowLeft`; voice `Square`, `Keyboard`, `Loader2`; machinery `UserRound`, `ArrowRightLeft`; Daugiau `MessageSquarePlus`, `LogOut`, `Share`, `Smartphone`, `WifiOff`, `Eye`; feedback `Bug`, `Lightbulb`.

**Docs vs code:** `docs/spec.md` v4 lists presets 4/6/8/10/12 and a 0→8→10→12 cycle; the code uses 6/7/8/9/10 (+0) and 0→8→9→10 (PeopleList.tsx:25-27; HoursSheet.tsx:130). Build from the code.
