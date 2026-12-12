import Foundation

// Piloto instrukcija — tekstai dažodžiui iš veb `apps/web/src/features/pilot/PilotGuide.tsx` (v39.1).
// `{host}` — serverio adresas (vebe `window.location.host`). Ekranų nuotraukų programėlėje nėra.
// Repozitorijus viešas: dalyvių vardų (rolės eilutė `who`, lentelės stulpelis „Kas") ir akto sumos čia nėra.

public enum PilotGuideContent {
    /// Piloto datos ir objektai — vienoje vietoje (veb `PILOT`).
    static let from = "2026-10-19"
    static let to = "2026-11-27"
    static let review = "10-30"
    static let sites = "2603 ir 2641"

    private static let fromShort = String(from.dropFirst(5))
    private static let toShort = String(to.dropFirst(5))

    public static let lead = "Ką pilote tikriname ir kodėl, ką kiekvienas dalyvis daro kasdien ir kas savaitę, ir kaip programėlę įsidėti į telefoną."

    public static let facts: [String] = [
        "**\(from) – \(toShort)**",
        "objektai **\(sites)**",
        "pirmos išvados **\(review)**",
    ]

    /// Vebe prieš šį sakinį — pastaba apie ekranų nuotraukas (programėlėje jų nėra).
    public static let feedbackNote = "Pastabas apie šią instrukciją rašykite per „pranešti apie klaidą“."

    /// Turinys: skyriaus id ir trumpas pavadinimas.
    public static let toc: [(id: String, title: String)] = [
        ("pg-tikslas", "Ką tikriname"),
        ("pg-dalyviai", "Kas dalyvauja"),
        ("pg-ritmas", "Savaitės ritmas"),
        ("pg-pradzia", "Pradžia"),
        ("pg-telefonas", "Programėlė telefone"),
        ("pg-dv", "Darbų vadovas"),
        ("pg-pv", "Projekto vadovas"),
        ("pg-td", "Techninis direktorius"),
        ("pg-sk", "Sąmatininkai"),
        ("pg-vadovybe", "Vadovybė"),
        ("pg-admin", "Administratorius"),
        ("pg-ziniarastis", "Žiniaraštis"),
        ("pg-klausimai", "Klausimai"),
    ]

    public static let sections: [HelpSection] = [
        tikslas, dalyviai, ritmas, pradzia, telefonas, dv, pv, td, sk, vadovybe, admin, ziniarastis, klausimai,
    ]

    // MARK: Skyriai

    private static let tikslas = HelpSection("pg-tikslas", "Ką tikriname ir kodėl", [
        .paragraph("Šešias savaites du objektai vedami sistemoje kartu su įprasta apskaita. Norime sužinoti, ar darbų vadovas gali kasdien per ~10 minučių telefone įvesti objekto dieną, ar projekto vadovas ir techninis direktorius iš to mato tikrą vaizdą, ir — svarbiausia — kas nepatogu. Pagal pastabas sistemą perdarysime."),
        .cards([
            HelpCard("Planavimas", "PV grafikas savaitėmis ir DV darbo planas dienomis.",
                     why: "Ar planas padeda dirbti, ar tik dar vienas darbas."),
            HelpCard("Žmonės ir technika", "DV užsako kitai savaitei, TD paskirsto objektams.",
                     why: "Kad TD matytų poreikį iš anksto, o DV — kas atvyks."),
            HelpCard("Kasdienis faktas", "Kas dirbo ir kiek, kokia technika ir operatorius, kokie darbai atlikti, nuotraukos.",
                     why: "Iš to susidaro žiniaraštis, objekto eiga ir žemėlapis."),
            HelpCard("Žiniaraštis", "Žmonių ir technikos valandos susideda iš telefono įrašų.",
                     why: "Palyginsime su įprastu tabeliu — ar galima juo remtis."),
            HelpCard("Patogumas", "Kiek laiko užtrunka, kas trukdo, ko trūksta.",
                     why: "Tai pagrindinis piloto rezultatas — pagal jį taisysime."),
        ]),
        .note("**Oficiali apskaita nesikeičia.** Aktai, ESDŽ ir tabeliai — kaip iki šiol. Sistemoje pilote išjungta: medžiagos, ESDŽ, atlyginimai ir duomenys į Excel. Nieko nereikia „pateikti“ ar „tvirtinti“ — kiekvienas paspaudimas išsaugomas iš karto."),
        .timeline([
            HelpTimelineItem(fromShort, "Pradžia, trumpas apmokymas telefonuose", key: true),
            HelpTimelineItem("Kas penktadienį", "30 min.: planas ir faktas, pastabos, ką taisome"),
            HelpTimelineItem(review, "Pirmos išvados: valandos, technika, darbai, nuotraukos, patogumas", key: true),
            HelpTimelineItem("Spalio pabaiga", "Dienos faktas už mėnesį lyginamas su aktu"),
            HelpTimelineItem(toShort, "Piloto pabaiga ir sprendimas, kaip toliau", key: true),
        ]),
        .subheading("Kaip vertinsime"),
        .table(head: ["Klausimas", "Kaip matuosime"], rows: [
            ["Ar DV įveda?", "Valandos ir faktas įvesti bent 4 iš 5 darbo dienų"],
            ["Ar tai nebrangu DV?", "Iki 10 min. per dieną (DV vertinimas)"],
            ["Ar faktas tikras?", "Mėnesio fakto suma sutampa su aktu arba skirtumai paaiškinti"],
            ["Ar PV ir TD mato daugiau?", "Atsilikimą ir poreikį pamato sistemoje, ne iš skambučio"],
            ["Ar sistema tinka?", "Kritinės klaidos ištaisomos per 2 darbo dienas; pastabų sąrašas su būsenomis"],
        ]),
    ])

    private static let dalyviai = HelpSection("pg-dalyviai", "Kas dalyvauja", [
        // Vebe dar stulpelis „Kas" su vardais — viešame repozitorijuje vardų nelaikome.
        .table(head: ["Rolė", "Ką daro sistemoje", "Kur"], rows: [
            ["Darbų vadovas (DV)",
             "Kasdien: žmonės ir valandos, technika, atlikti darbai, nuotraukos; kas savaitę — užsakymai ir darbo planas",
             "Telefonas"],
            ["Projekto vadovas (PV)", "Grafikas, eigos peržiūra, fakto sulyginimas, aktai", "Kompiuteris"],
            ["Techninis direktorius (TD)", "Kas savaitę paskirsto techniką ir žmones objektams", "Kompiuteris"],
            ["Sąmatininkai (SK)", "Mėnesio aktas sistemoje ir palyginimas su faktu", "Kompiuteris"],
            ["Vadovybė", "Žiūri žemėlapį, planą ir eigą, dalyvauja penktadienio peržiūroje", "Kompiuteris"],
            ["Administratorius", "Prieigos, darbininkų sąrašas, pagalba ir pastabų tvarkymas", "Kompiuteris"],
        ]),
    ])

    private static let ritmas = HelpSection("pg-ritmas", "Savaitės ritmas", [
        .table(head: ["Kada", "Kas", "Ką daro"], rows: [
            ["Kasdien", "DV", "Dienos pabaigoje telefone: žmonės ir valandos, technika, atlikti darbai, nuotraukos (~10 min.)"],
            ["Iki ketvirtadienio", "DV", "Telefone [[Užsakymai]]: kitos savaitės žmonės ir technika"],
            ["Ketvirtadienį", "TD", "[[Technika ir žmonės]] → [[Paskirstymas (TD)]]: paskirsto kitai savaitei"],
            ["Penktadienį", "DV, PV", "DV — kitos savaitės darbo planas; PV — grafikas ir eiga; visi — 30 min. peržiūra"],
            ["Mėnesio pabaigoje", "SK, PV", "Aktas sistemoje ir palyginimas su dienos faktu"],
        ]),
    ])

    private static let pradzia = HelpSection("pg-pradzia", "Pradžia visiems", [
        .numbers([
            "Adresas — **{host}**. Paspauskite [[Prisijungti su Microsoft]]: jungiamasi įmonės paskyra `@tkeliai.lt` — tuo pačiu slaptažodžiu kaip el. paštas.",
            "Jei matote [[Laukiama prieigos]] — paskambinkite administratoriui; suteikus prieigą paspauskite [[Tikrinti prieigą]].",
            "Geltona juosta viršuje primena, kad tai bandomoji aplinka. Joje — [[apie pilotą]] ir [[pranešti apie klaidą]]: klaida ar pageidavimas išsiunčiamas kartu su ekrano vaizdu.",
            "Kai pasirodo [[Yra nauja versija…]] — išsaugokite pradėtą įrašą ir paspauskite [[Atnaujinti]].",
        ]),
        .info("Kas nepatogu, neaišku ar neveikia — rašykite iš karto per [[pranešti apie klaidą]], nelaukdami penktadienio. Kiekviena pastaba registruojama ir į ją atsakoma."),
        .feedback,
    ])

    private static let telefonas = HelpSection("pg-telefonas", "Programėlė telefone", [
        .paragraph("Sistemą galima įsidėti į telefono pradžios ekraną kaip programėlę: ikona **„Keliai“**, atsidaro visame ekrane be naršyklės juostų. Atsisiųsti nieko nereikia."),
        .subheading("iPhone"),
        .numbers([
            "Atidarykite **Safari** ir įveskite **{host}**.",
            "Paspauskite bendrinimo mygtuką [[Bendrinti]] (kvadratas su rodykle aukštyn). Naujesnėse iOS jis paslėptas po [[⋯]] adreso juostoje.",
            "Slinkite žemyn ir pasirinkite [[Pridėti į pradžios ekraną]] (angliškai ''Add to Home Screen''). Jei matote jungiklį „Atidaryti kaip žiniatinklio programą“ — palikite įjungtą.",
            "Pavadinimas — „Keliai“. Paspauskite [[Pridėti]] viršuje dešinėje.",
            "Atidarykite ikoną **Keliai** ir **prisijunkite dar kartą** — programėlė turi atskirą prisijungimą nuo Safari, tai normalu.",
        ]),
        .subheading("Android"),
        .numbers([
            "Atidarykite **Chrome** ir įveskite **{host}**, prisijunkite.",
            "Paspauskite meniu ⋮ (trys taškai viršuje dešinėje).",
            "Pasirinkite [[Įdiegti programą]]. Jei jo nėra — [[Pridėti į pradžios ekraną]] (kai kuriuose telefonuose „Pridėti prie pagrindinio ekrano“).",
            "Patvirtinkite [[Įdiegti]] arba [[Pridėti]] — ikona **Keliai** atsiras pradžios ekrane arba programų sąraše.",
            "**Samsung Internet**: [[≡]] → „Pridėti puslapį prie“ → „Pradžios ekranas“.",
        ]),
        .note("**Telefone atsidarė kompiuterio versija?** Viršuje dešinėje paspauskite [[Telefono versija]] (kompiuteryje ši nuoroda — kairiojo meniu apačioje)."),
    ])

    private static let dv = HelpSection("pg-dv", "", [
        .role(who: "", title: "Darbų vadovas",
              tags: ["Telefonas", "Kasdien ~10 min.", "Ketvirtadienį — užsakymai", "Penktadienį — darbo planas"]),
        .paragraph("Telefone apačioje — skirtukai [[Žmonės]] [[Darbai]] [[Įrašai]] [[Užsakymai]] [[Daugiau]]. Viršuje — diena ([[‹]] [[›]], „į šiandien“ grąžina) ir objektas (paspaudus galima pakeisti). Geriausia įvesti dienos pabaigoje; pamirštą dieną galima užpildyti vėliau, pasirinkus ją su [[‹]]."),
        .subheading("Kasdien"),
        .step(n: 1, title: "Žmonės ir valandos", blocks: [
            .paragraph("Skirtukas [[Žmonės]]. Sąraše automatiškai yra visi, kurie per paskutines 14 dienų dirbo šiame objekte. **Pirmą dieną sąrašas tuščias** — savo brigadą pridėkite [[Pridėti žmogų]]; nuo kitos dienos ji bus sąraše pati."),
            .bullets([
                "Visiems vienodai: [[Visiems: 8]] (arba 6–10) — arba [[Laikas]]: nuo–iki ir pertrauka visiems, [[Įrašyti visiems]].",
                "Kaip vakar: [[Kaip vakar]] — nukopijuoja vakarykštes valandas ir laiką.",
                "Vienam žmogui: palieskite jo valandas → [[Laikas]]: [[Pradžia]] ir [[Pabaiga]] (greiti mygtukai arba būgnas), [[Pertrauka]] → [[Įrašyti]]. Jei laiko nereikia — [[Tik valandos]].",
                "Kas nedirbo — braukite eilutę kairėn arba [[⋯]] → [[Pašalinti]].",
                "Jei žmogaus sąraše išvis nėra — praneškite PV arba administratoriui.",
            ]),
            .muted("Vienam žmogui — iki 14 val. per dieną visuose objektuose."),
        ]),
        .step(n: 2, title: "Technika ir operatoriai", blocks: [
            .paragraph("Tame pačiame [[Žmonės]] ekrane žemiau — skiltis [[Technika]]: mašinos, kurias TD paskyrė šiai dienai."),
            .bullets([
                "Valandos — kaip žmonėms: [[8 val.]] arba palieskite skaičių.",
                "Operatorius — palieskite vardą po mašina ir pasirinkite, kas iš tikrųjų dirbo.",
                "Dirbo nepaskirta mašina — [[+ Kita mašina]].",
                "Palikite pažymėtą [[Kartu įrašyti operatoriaus valandas žiniaraštyje]].",
            ]),
        ]),
        .step(n: 3, title: "Atlikti darbai ir kiekiai", blocks: [
            .paragraph("Skirtukas [[Darbai]] — numatyta [[Savaitė]] (galima perjungti į [[Diena]]). Darbai sugrupuoti pagal sąmatos skyrius."),
            .bullets([
                "Savaitėje po darbu — dienos [[Pr]]…[[S]]. Įrašykite savaitės sumą — ji pati išsidėlios per dienas. Palietus dieną — slankikliai: didinant vieną dieną, kitos mažėja, savaitės suma nesikeičia.",
                "[[✓]] — atlikta tiek, kiek planuota; [[Likutis]] — visas sąmatos likutis vienu paspaudimu; palietus skaičių — tikslus kiekis.",
                "Darbo nėra plane — [[Pasirinkti darbus]]: visa sąmata su paieška.",
                "Balsu — [[Pasakyti]]: sistema pasiūlo eilutes ir kiekius — patikrinkite ir [[Įrašyti pažymėtus]]. Kol nepaspaudėte, niekas neįrašoma.",
                "[[Nebaigti darbai]] — kas suplanuota anksčiau ir dar neatlikta.",
            ]),
        ]),
        .step(n: 4, title: "Nuotraukos ir įrašai", blocks: [
            .paragraph("Skirtukas [[Įrašai]] → [[Naujas įrašas]]."),
            .bullets([
                "Rūšis: [[Pastaba]], [[Trūkumas]], [[Atlikta]] arba [[Sauga]]; trumpas tekstas.",
                "[[Fotografuoti]] arba [[Iš galerijos]] — iki 5 nuotraukų.",
                "[[Vieta]] — paspauskite objekte: nuotrauka bus matoma žemėlapyje ten, kur padaryta.",
                "[[Skelbti]]. Ištaisytą trūkumą atidarykite ir paspauskite [[Pažymėti ištaisytu]].",
            ]),
        ]),
        .note("**Nieko nereikia pateikti.** Kiekvienas paspaudimas išsaugomas iš karto. Be ryšio įrašai neišsisaugo — jei matote klaidą, pabandykite, kai atsiras ryšys."),
        .subheading("Kas savaitę"),
        .step(n: 5, title: "Iki ketvirtadienio — užsakymai", blocks: [
            .paragraph("Skirtukas [[Užsakymai]] → [[Kita savaitė]]."),
            .bullets([
                "Eilutė [[Žmonės]] — kiek žmonių reikės ir kuriomis dienomis.",
                "[[+ Užsakyti techniką]] — mašinų tipai ir kiekis.",
                "Paspaudę eilutę galite pridėti **prierašą** TD, pvz. „volas su plokštėmis“ ar „reikia Jono Jonaičio“.",
                "Ketvirtadienį TD paskirsto. Užsakyti ir [[Ši savaitė]] skiltyje galima — tai skubus prašymas (TD mato lentoje; jei reikia šiandien ar rytoj — paskambinkite). Paskirtą mašiną galite perkelti į kitą savo objektą.",
            ]),
        ]),
        .step(n: 6, title: "Penktadienį — kitos savaitės darbo planas", blocks: [
            .paragraph("Kompiuteryje: [[Objektai]] → objektas → [[Planas]], viršuje [[Rodyti: Darbo planas (DV)]] (šalia — ženkliukas [[✎ keičiate savo darbo planą (DV)]]). Prie darbo paspauskite 📅 → [[Planuoti nuo–iki]]: datos ir kiekis → [[Įrašyti]]. Arba langelyje įveskite skaičių ir Enter. Kol eilutės nekeitėte, matote PV **grafiką** — blankiai brūkšniuotą, mažu pilku skaičiumi. Pirmas jūsų pakeitimas eilutę perima (prie pavadinimo atsiranda [[DV]]): grafiko kopija tampa jūsų planu, bet **ryškūs (mėlyni, paryškinti) — tik jūsų pakeisti langeliai**; kur palikote kaip grafike — lieka blankūs. Mažas skaičius langelio kampe su punktyru — kiek tą dieną buvo grafike. Suplanuoti darbai tą dieną matysis telefone, skiltyje „Šios dienos planas“."),
            .muted("Išvalyti kelis langelius iš karto: pažymėkite sritį (tempkite pele arba Shift + spustelėjimas / Shift + rodyklės) ir paspauskite [[Delete]] (arba dešiniuoju pelės mygtuku → [[Išvalyti pažymėtą planą]]). Norite pradėti nuo nulio — pažymėkite visą eilutę ir Delete."),
            .muted("Persigalvojote? Dešiniuoju pelės mygtuku ant eilutės langelio → [[Grąžinti PV grafiką]] — jūsų planas šiai eilutei ištrinamas, vėl galioja PV grafikas."),
            .muted("Faktas nesutampa su matavimu? Plane — [[Pasiūlyti sulyginimą…]], PV patvirtins."),
        ]),
    ])

    private static let pv = HelpSection("pg-pv", "", [
        .role(who: "", title: "Projekto vadovas",
              tags: ["Kompiuteris", "Kas savaitę", "Mėnesio pabaigoje — aktas"]),
        .paragraph("Objekto puslapio skirtukai: [[Kortelė]], [[Įrašai]], [[Sąmata]], [[Planas]], [[Aktai]], [[Vykdymas]]."),
        .subheading("Pirmą savaitę"),
        .numbers([
            "Patikrinkite objektus: [[Kortelė]] ir [[Sąmata]] — ar suma sutampa su sutartimi.",
            "Vieta žemėlapyje įvesta iš projekto; pataisyti — [[Kortelė]] → [[Keisti vietą]].",
            "Grafikas įkeltas iš MS Project (2603, 2641): [[Planas]] → [[Rodyti: Grafikas (PV)]] — patikrinkite ir keiskite ten (📅 [[Planuoti nuo–iki]] arba langelyje). Ženkliukas [[✎ keičiate grafiką (PV)]] — jūsų įrašai yra grafikas; DV darbo plano jie nekeičia.",
        ]),
        .subheading("Kas savaitę"),
        .bullets([
            "[[Planas]] su [[Faktas]], [[Rodyti: Darbo planas (DV)]]: blankiai brūkšniuota — kaip grafike (DV neplanavo ar nekeitė), ryškiai mėlyna — DV pakeitė, mažas skaičius kampe — kiek buvo grafike, [[DV]] prie pavadinimo — eilutę perėmė DV (jūsų grafiko pakeitimai jos nebekeičia); kur atsiliekama; ⚠ — užaktuota daugiau nei atlikta.",
            "Atsilieka — [[Rodyti: Grafikas (PV)]], dešiniu pelės mygtuku → [[Perplanuoti likutį pagal faktą…]] (keičiamas grafikas; DV perimtų eilučių darbo planą perplanuoja DV)",
            "[[Sulyginimo pasiūlymai: N]] → [[Patvirtinti]] arba [[Atmesti]]; pagal savo matavimą — [[Sulyginti faktą…]]",
            "[[Įrašai]] — atviri trūkumai; [[Žemėlapis]] — kas, kur ir kiek dirbo.",
            "Valandos — [[DLA Žiniaraštis]] ir objekto [[Kortelė]].",
        ]),
        .subheading("Mėnesio pabaigoje"),
        .paragraph("Kartu su sąmatininkais aktą (2603 — Nr. 2 už spalį) įveskite ir sistemoje ([[Aktai]] → mėnuo → [[Naujas aktas]]) ir palyginkite su dienos faktu."),
        .info("Technikos ir žmonių paskirstymą tvirtina techninis direktorius. Jūs [[Technika ir žmonės]] matote ir galite užsakyti per [[Mano užsakymai]]."),
    ])

    private static let td = HelpSection("pg-td", "", [
        .role(who: "", title: "Techninis direktorius", tags: ["Kompiuteris", "Ketvirtadienį"]),
        .paragraph("Meniu [[Technika ir žmonės]] → [[Paskirstymas (TD)]]. Savaitė — [[‹ Ši savaitė ›]], vaizdas — [[Savaitės]] arba [[Dienos]]."),
        .note("**Pradžioje:** paskirstykite techniką ir žmones \(sites) ir **einamajai** savaitei — kitaip DV telefone skiltyje „Technika“ nieko nematys. Technikos kortelėse nurodykite nuolatinius operatorius."),
        .numbers([
            "Viršuje **„Objektų poreikis ir paskirta“** — DV užsakymai: „Žmonės 0/5“, „Gruntiniai volai 0/2“. Žalia — padengta, raudona — trūksta.",
            "Paspauskite poreikio žymą → pažymėkite iš **Siūloma**, **Laisvi** arba **Užimti kitur (perkelti)**. **Nedirba** — atostogos ir nedarbingumas iš Vecticum.",
            "Greitai: [[Visas objektas kaip praeitą savaitę]] arba ↺ objekto langelyje.",
            "Apačioje [[Technika]] | [[Darbuotojai]]: langelis → objektas, [[— Laisva —]] arba [[Dienomis…]]. Darbuotojai — pagal rūšį: [[Kelio darbininkai]] skirstomi į objektus, [[Mechanizatoriai]] — prie technikos (operatoriumi galima pasirinkti tik mechanizatorių).",
            "Dryžuotas langelis — nedirba; raudonas rėmelis — paskirtas, nors nedirba.",
        ]),
        .paragraph("Technikos kortelė — paspauskite pavadinimą arba [[+ Technika]]: tipas, valst. Nr., **nuolatinis operatorius**, būsena. Įkainių pilote nevedame."),
    ])

    private static let sk = HelpSection("pg-sk", "", [
        .role(who: "", title: "Sąmatininkai", tags: ["Kompiuteris", "Mėnesio pabaigoje"]),
        .numbers([
            "Aktą ruošiate kaip įprastai, tada įvedate ir sistemoje: objektas → [[Aktai]] → mėnuo → [[Naujas aktas]] → kiekiai → [[Išsaugoti]] → [[Pateikti]] → [[Pasirašytas]].",
            "Palyginkite su faktu: [[Planas]] su [[Faktas]] — eilutėse „akt. … · fakt. …“; [[Vykdymas]] — F2 ir F‑3.",
            "2603 — aktas Nr. 2 už spalį; 2641 — jei spalį bus aktuojama.",
        ]),
    ])

    private static let vadovybe = HelpSection("pg-vadovybe", "", [
        .role(who: "", title: "Vadovybė", tags: ["Kompiuteris", "Penktadienio peržiūra"]),
        .bullets([
            "[[Žemėlapis]] — kur ir kas dirbo bet kurią dieną; [[▶]] — dieną po dienos.",
            "[[Bendras planas]] — visi objektai, grafikas, darbo planas ir faktas.",
            "Objekto [[Kortelė]] — valandos, technika, aktuota suma.",
        ]),
    ])

    private static let admin = HelpSection("pg-admin", "", [
        .role(who: "", title: "Administratorius", tags: ["Kompiuteris", "Pagal poreikį"]),
        .bullets([
            "**Prieigos:** [[Administravimas]] → [[Vadovai]] → [[+ Naujas vadovas]]: el. paštas, pareigos, prieigos rolės.",
            "**Darbuotojai:** [[Sinchronizuoti su Vecticum]]; ko nėra — [[+ Naujas darbuotojas]] (su pareigomis).",
            "**Nauji objektai:** [[Objektai]] → [[+ Naujas objektas]] (gali ir PV, TD); duomenys keičiami objekto viršuje — [[Keisti objektą]]. Sąmatą įkelia administratorius.",
            "**Pastabos:** meniu [[Pranešimai]] — atsakymas ir būsena.",
        ]),
    ])

    private static let ziniarastis = HelpSection("pg-ziniarastis", "Žiniaraštis (tabelis)", [
        .paragraph("Žiniaraštis atskirai nepildomas: jį sudaro DV valandos telefone (žmonės ir operatoriai). Kompiuteryje — [[DLA Žiniaraštis]]: [[Žmonės]] | [[Technika]], [[Lentelė]] | [[Diena]], objektas arba [[Visi objektai]]. Langelį galima pataisyti (4–12 val., ±0,5, pašalinti). Visi įrašai pilote lieka „Juodraštis“ — tvirtinimo nenaudojame. Po dviejų savaičių žiniaraštį palyginsime su įprastu tabeliu."),
    ])

    private static let klausimai = HelpSection("pg-klausimai", "Dažni klausimai", [
        .faq([
            HelpFaq("Neprisijungiu arba matau „Laukiama prieigos“",
                    "Jungiamasi tik įmonės paskyra @tkeliai.lt. „Laukiama prieigos“ — prieigos dar nėra: paskambinkite administratoriui, po to „Tikrinti prieigą“."),
            HelpFaq("Sąraše nėra žmogaus", "„Pridėti žmogų“ ir paieška. Nerandate — praneškite PV arba administratoriui."),
            HelpFaq("Nematau technikos", "Rodoma tai, ką TD paskyrė šiai dienai. Dirbusią nepaskirtą mašiną pridėkite „+ Kita mašina“."),
            HelpFaq("Įvedžiau ne tą dieną ar ne tą skaičių", "Pasirinkite dieną su ‹ › ir pataisykite tame pačiame ekrane."),
            HelpFaq("Kas įvedė ar pakeitė įrašą?",
                    "Prie įrašo (valandos, atlikti darbai, technika, faktas, aktai, žemėlapis) paspauskite mažą ⓘ — matysite, kas ir kada įvedė, o jei keitė kitas žmogus ar vėliau — kas ir kada keitė."),
            HelpFaq("Nėra ryšio objekte", "Be ryšio įrašai neišsisaugo. Įveskite vėliau — dieną galima pasirinkti bet kada."),
            HelpFaq("Kaip pranešti apie klaidą ar pasiūlyti?",
                    "Geltonoje juostoje — „pranešti apie klaidą“: „Klaida“ arba „Pageidavimas“, aprašymas ir „Siųsti“. Ekrano vaizdas pridedamas automatiškai."),
        ]),
    ])
}
