import Foundation

// Pagalbos straipsniai — tekstai dažodžiui iš veb `apps/web/src/features/help/*Article.tsx`.
// Ekrano nuotraukų programėlėje nėra (vebe jos — tik iliustracijos).

enum HelpArticles {
    // MARK: Valandos kompiuteryje (žiniaraštis) — ZiniarastisArticle.tsx

    static let ziniarastis = HelpTopic(
        id: "ziniarastis",
        title: "Valandos kompiuteryje (žiniaraštis)",
        description: "Rašykite tiesiai į langelį kaip Excel: keli langeliai, Kaip vakar, įklijavimas.",
        symbol: "tablecells",
        feature: "timesheet",
        sections: [
            HelpSection("kur", "Kur pildyti", [
                .paragraph("Kompiuteryje atidarykite „DLA Žiniaraštis“. Viršuje pasirinkite, ką pildote: „Objektas“ (vieno objekto žmonės pagal dienas), „Mano valandos“ (jūsų valandos visuose objektuose — DV ir PV, susietiems su darbuotojo kortele) arba „Visi objektai“ (visų objektų lentelės ir suvestinės). Jūsų objektai (kur esate PV ar DV, kur neseniai dirbote ar pildėte valandas) sąraše rodomi pirmi, o jei jų nedaug — ir mygtukais šalia."),
                .paragraph("Objekto lentelėje pirma jūsų eilutė („Jūs“), toliau žmonės, dirbę šiame objekte per 2 savaites, apačioje — kitų įmonių žmonės. Kitą žmogų pridėkite lauke „Pridėti žmogų į lentelę…“ (rašykite dalį vardo, Enter) arba mygtuku „Kitos įmonės žmogus“. Visus darbuotojus parodo varnelė „Rodyti visus darbuotojus“."),
            ]),
            HelpSection("visi", "Pridėti žmogų vaizde „Visi objektai“", [
                .paragraph("Pasirinkite „Objektai“ arba „Darbų vadovai“. Po reikiamos grupės lentele įrašykite dalį vardo arba įmonės pavadinimo ir pasirinkite žmogų. Jei pridėta eilutė tuščia, ją galite pašalinti paspaudę × prie vardo. Grupėje „Darbų vadovai“ įvesdami valandas pasirinkite objektą."),
            ]),
            HelpSection("ivesti", "Kaip įvesti valandas", [
                .paragraph("Spustelėkite langelį ir iš karto rašykite skaičių: 8, 7,5 arba 7:30. Enter — įrašo ir pereina žemyn, Tab — į dešinę, rodyklės — į bet kurią pusę, Esc — atšaukia. Antras spustelėjimas ant to paties langelio, Enter ar F2 — keisti esamą reikšmę."),
                .paragraph("Kelis langelius pažymėkite pele (tempdami) arba Shift + rodyklėmis; visą dieną — spustelėję datą viršuje, visą eilutę — vardą. Pažymėtiems: mygtukai 4, 6, 8, 10, 12 val., „Kaip vakar“ (ankstesnės darbo dienos valandos, kelioms dienoms — grandine), „Kaip prieš savaitę“, „Išvalyti“ (arba Delete). Pildant valandas savaitgaliai ir šventės praleidžiami, jei pažymėta ir darbo dienų. Ctrl+Enter įrašo rašomą reikšmę visiems pažymėtiems."),
                .paragraph("Ctrl+C nukopijuoja pažymėtus langelius, Ctrl+V įklijuoja — ir iš Excel (tuščias Excel langelis išvalo valandas). Ctrl+Z arba „Atšaukti“ grąžina paskutinį pakeitimą."),
            ]),
            HelpSection("spalvos", "Ką reiškia spalvos", [
                .paragraph("Pilkas langelis — juodraštis, geltonas — pateiktas tvirtinti, žalias — patvirtintas, raudonas — grąžintas taisyti. Pateiktų, patvirtintų ir užrakinto mėnesio langelių keisti negalima (jie praleidžiami ir apie tai parašoma virš lentelės). Oranžinis taškelis kampe — tą dieną žmogus dirbo ir kitame objekte (užveskite pelę — kur ir kiek)."),
                .paragraph("Keli langeliai įrašomi kartu: arba visi, arba nė vienas. Bendra dienos riba visuose objektuose — 14 val.; jei ji viršijama, klaida parodo žmogų ir dieną."),
            ]),
        ])

    // MARK: Kelionės lapai — KelionesLapaiArticle.tsx

    static let kelionesLapai = HelpTopic(
        id: "keliones-lapai",
        title: "Kelionės lapai",
        description: "Kuro ir rodmenų apskaita mašinoms: suvestinė, lapas, patikra, telefonas, MS-2.",
        symbol: "fuelpump",
        feature: "waybills",
        sections: [
            HelpSection("kas", "Kas tai ir kam", [
                .paragraph("Dabar kiekvienai mašinai per mėnesį ranka pildomas popierinis kelionės lapas (forma MS-2): kuro pylimai, spidometro ar motovalandų skaitiklio rodmenys, tepalai. Kitoje lapo pusėje — žiniaraštis: kur ir kiek valandų mašina dirbo. Vėliau visa tai perrašoma į Excel."),
                .paragraph("Sistemoje tas pats pildoma kompiuteryje arba telefone, sunaudojimas skaičiuojamas automatiškai, klaidos matomos iš karto, o valandos palyginamos su tuo, ką apie tą pačią mašiną jau įvedė darbų vadovai."),
                .box([
                    .paragraph("**Trumpai, kaip tai veikia**"),
                    .bullets([
                        "**Vienas lapas — viena mašina vienam mėnesiui.** Lape: antraštė (numeris, vairuotojas, rodmenys ir kuro likutis mėnesio pradžioje ir pabaigoje, normos), dienos ir žiniaraščio eilutės.",
                        "**Kompiuteryje** — mėnesio suvestinė visai technikai ir lapo redaktorius lentelės pavidalu, kaip popieriuje.",
                        "**Telefone** — vienos dienos įvedimas: skaitiklio rodmuo, kuras, tepalai. Mėnesio lapas sukuriamas pats, įrašant pirmą dieną.",
                        "**Spausdinimas** — forma MS-2 ir žiniaraštis, A4.",
                        "**Pildyti gali kiekvienas naudotojas, turintis prieigą**; uždaryti, atidaryti iš naujo ir pašalinti lapą gali tik vadovas.",
                    ]),
                ]),
            ]),
            HelpSection("auto", "Kas skaičiuojama automatiškai", [
                .table(head: ["Rodiklis", "Kaip skaičiuojama"], rows: [
                    ["Rida / motovalandos per mėnesį", "Rodmuo pabaigoje − rodmuo pradžioje. Pabaigos rodmuo — įvestas arba paskutinis dienos rodmuo."],
                    ["Kuro gauta", "Pylimų suma: iš savo kolonėlės ir „iš kitur“."],
                    ["Sunaudota faktiškai", "Likutis pradžioje + gauta − likutis pabaigoje."],
                    ["Sunaudota pagal normą", "Rida / 100 × norma 100 km + motovalandos × norma motovalandai. Jei norma sudėtinė (priekaba, žiemos priedas), reikšmė įrašoma ranka."],
                    ["Ekonomija / pereikvojimas", "Pagal normą − faktiškai: pliusas — ekonomija, minusas — pereikvojimas."],
                ]),
                .paragraph("Skaičiavimas patikrintas pagal tris atsiųstus spalio mėnesio popierinius lapus (VW Crafter, Renault Midlum, Bobcat) — skaičiai sutapo su popieriumi."),
            ]),
            HelpSection("suvestine", "1. Mėnesio suvestinė", [
                .paragraph("Skyrius „Kelionės lapai“. Visa nenurašyta technika pasirinktą mėnesį: vairuotojas, lapo numeris, rida, motovalandos, darbų vadovų įvestos valandos, kuras, sunaudojimas pagal normą ir faktiškai, skirtumas, būsena. Viršuje — visų lapų sumos. Yra filtras (visa technika / su lapais / be lapo), paieška ir eksportas į CSV. Prie mašinos be lapo — mygtukas „Pradėti lapą“."),
            ]),
            HelpSection("lapas", "2. Mašinos lapas: kuras ir rodmenys", [
                .paragraph("Antraštė, po ja — gyva suvestinė, kuri perskaičiuojama rašant. Žemiau — dienų lentelė, kaip popieriuje: kuras, skaitiklio rodmuo, tepalai ir AdBlue, pastaba. Enter ir rodyklės perkelia į kitą eilutę. Naujas lapas pradžios rodmenis ir kuro likutį pats paima iš ankstesnio lapo pabaigos, o normas — iš mašinos kortelės."),
            ]),
            HelpSection("patikra", "3. Patikra ir žiniaraštis", [
                .paragraph("**Patikra.** Raudonai — klaidos: rodmuo mažesnis už ankstesnį, neigiamas sunaudojimas. Geltonai — įspėjimai: per didelis šuolis per dieną, skirtumas nuo normos didesnis nei 15\u{00A0}%. Pildyti ir išsaugoti jos netrukdo (popieriniai lapai būna nepilni), tačiau su klaidomis lapo uždaryti negalima."),
                .paragraph("**Žiniaraštis.** Viršuje — ranka įvestos eilutės: reisai, maršrutai, darbas ne sistemos objektuose. Žemiau — tos mašinos valandos, kurias darbų vadovai jau įvedė telefone. Jos tik rodomos — antrą kartą vesti nereikia. Apačioje — palyginimas su skaitikliu: „skaitiklis rodo 12 val. daugiau, nei užrašyta“."),
            ]),
            HelpSection("telefonas", "4. Telefonas", [
                .paragraph("Pradžios ekrane — plytelė „Kelionės lapai“. Pirmiausia rodoma „mano“ objektų technika pasirinktą dieną, kita — per paiešką. Mašinos lakšte įvedamas spidometro arba motovalandų rodmuo (matomas paskutinis rodmuo ir prieaugis; mažesnio už paskutinį įrašyti neleidžia), kuras, tepalai, pastaba."),
                .paragraph("Jei tą pačią dieną per tą laiką pakeitė kitas žmogus, įrašas tyliai neperrašomas: parodomas pranešimas ir lakštas atsidaro su naujais duomenimis."),
            ]),
            HelpSection("spausdinimas", "5. Spausdinimas: forma MS-2 ir žiniaraštis", [
                .paragraph("Lape — mygtukas „Spausdinti“. Spausdinama forma MS-2 ir žiniaraštis, kuriame ranka įvestos eilutės ir darbų vadovų įrašai pateikiami kartu. Formatas — A4."),
            ]),
            HelpSection("kortele", "Mašinos kortelė: kuras, skaitiklis, normos", [
                .paragraph("Technikos kortelėje („Technika ir žmonės“ → mašina → dalis „Kelionės lapams“) nurodoma tai, ką naujas lapas paima automatiškai:"),
                .table(head: ["Laukas", "Galimos reikšmės"], rows: [
                    ["Kuras", "Dyzelinas · Benzinas · Dujos"],
                    ["Skaitiklis", "**Spidometras (km)** — automobiliai, sunkvežimiai;\n**Motovalandos** — ekskavatoriai, krautuvai, volai ir kita statybinė technika;\n**Spidometras ir motovalandos** — mašinos su abiem skaitikliais, pvz. sunkvežimis su kranu."],
                    ["Norma, l/100 km", "Skaičius; taikoma ridai."],
                    ["Norma, l/motoval.", "Skaičius; taikoma motovalandoms."],
                    ["Normos pastaba", "Tekstas, pvz. „F7/Š6/K5“, „su priekaba“, „žiemos priedas“."],
                ]),
                .paragraph("Pagal skaitiklio rūšį lape ir telefone rodomi tik reikalingi stulpeliai ir laukai. Kol skaitiklis kortelėje nenurodytas, rodomi abu — spidometras ir motovalandos."),
            ]),
            HelpSection("nepadaryta", "Kas dar nepadaryta", [
                .bullets([
                    "**Kuro normos dar neįkeltos.** Įmonė patvirtino, kad normos yra. Gavus normų sąrašą pagal mašinas, jos bus įkeltos į technikos korteles; iki tol normą galima įrašyti kortelėje arba tiesiai lape.",
                    "**Technikos kortelėse dar neužpildyta** kuro rūšis ir skaitiklio rūšis — jas galima įkelti kartu su normomis.",
                ]),
            ]),
        ])

    // MARK: Kelionės lapas telefone: kaip pildyti — LapasTelefoneArticle.tsx

    static let lapasTelefone = HelpTopic(
        id: "lapas-telefone",
        title: "Kelionės lapas telefone: kaip pildyti",
        description: "Instrukcija mechanizatoriui ir darbų vadovui: pradėti, baigti, kuras, patvirtinimas.",
        symbol: "iphone",
        feature: "drivers",
        sections: [
            HelpSection("kam", "Kam tai", [
                .paragraph("Popierinį kelionės lapą (MS-2) ir jo antrą pusę — žiniaraštį — mechanizatorius arba vairuotojas pildo pats savo telefone, o objekto darbų vadovas eilutes patvirtina taip pat telefone. Nieko diegti nereikia — tai interneto puslapis."),
                .box([
                    .paragraph("**Trumpai**"),
                    .bullets([
                        "**Mechanizatorius:** ryte „Pradėti darbą“, vakare „Baigti darbą“. Pervažiavus — „Atvykau kitur“, pylus kurą — „Pyliau kurą“. Laikas įsirašo pats.",
                        "**Darbų vadovas:** gauna pranešimą, kad jo objekte užbaigta eilutė, ir spaudžia „Tvirtinti“ (tai jo parašas) arba „Grąžinti“ su pastaba.",
                        "**Pamiršus paspausti** — dieną galima užpildyti ranka skirtuke „Forma“ (šį ir praėjusį mėnesį).",
                    ]),
                ]),
            ]),
            HelpSection("prisijungimas", "1. Prisijungimas (mechanizatoriui, vairuotojui)", [
                .numbers([
                    "Telefono naršyklėje atidarykite sistemos adresą su **/lapas** gale (nuorodą duos darbų vadovas; ją patogu išsaugoti telefono pradžios ekrane).",
                    "Įveskite savo telefono numerį ir spauskite „Gauti kodą“. Per minutę ateis SMS su 6 skaitmenų kodu — įveskite jį.",
                    "Pasirinkite mašiną. Jūsų mašinos — sąrašo viršuje („Mano mašinos“), kitas rasite per paiešką pagal valstybinį numerį ar pavadinimą.",
                ]),
                .paragraph("Telefonas prisijungimą įsimena 60 dienų. Jei kodas neateina — jūsų numerio nėra darbuotojų sąraše: kreipkitės į darbų vadovą. Vadovai ir darbų vadovai jungiasi kaip įprasta (per Microsoft) ir tą patį ekraną randa telefono pradžioje — plytelė „Kelionės lapai“."),
            ]),
            HelpSection("diena", "2. Darbo diena — keturi mygtukai", [
                .table(head: ["Kada", "Mygtukas", "Ką įvesti"], rows: [
                    ["Pradedate dirbti", "**Pradėti darbą**", "Objektas (artimiausi ir neseniai lankyti — viršuje) arba maršrutas žodžiais, pvz. „Telšiai–Pikeliai–Telšiai“. Varnelė „mašiną patikrinau — tvarkinga“. Skaitiklio rodmuo — jei žinote."],
                    ["Pervažiavote į kitą objektą", "**Atvykau kitur**", "Naujas objektas ar vieta. Ankstesnė eilutė užsidaro tuo pačiu laiku."],
                    ["Pylėte kurą", "**Pyliau kurą**", "Litrai (galima paliesti 40 / 60 / 80 / 100 / 150 / 200) ir iš kur pilta."],
                    ["Baigiate dirbti", "**Baigti darbą**", "Skaitiklio rodmuo (spidometras arba motovalandos), pietų pertrauka, pastaba (remontas, prastova). Apačioje matote, kiek valandų bus įrašyta."],
                ]),
                .paragraph("Laikas — tas, kada paspaudėte. Jei žymite vėliau, lauke „Laikas“ nurodykite, kada iš tikrųjų pradėjote ar baigėte. Valandos apvalinamos iki 15 minučių, pietų pertrauka atimama. Pamiršus paspausti „Baigti“, kitą dieną programėlė pirmiausia paprašys užbaigti vakarykštį darbą."),
                .paragraph("Kai atsidaro klaviatūra, ekranas susitraukia — lieka tik laukas, į kurį rašote, ir mygtukas virš klaviatūros. Puslapis nedidinamas nei pirštais, nei palietus lauką."),
            ]),
            HelpSection("tvirtinimas", "3. Darbų vadovo patvirtinimas", [
                .paragraph("Užbaigta eilutė objekte iš karto atsiranda to objekto darbų vadovo sąraše „Laukia patvirtinimo“, o jo telefonas gauna pranešimą (jei „Priminimuose“ įjungti pranešimai telefone). Mechanizatorius prie kiekvienos eilutės mato būseną:"),
                .table(head: ["Būsena", "Ką reiškia"], rows: [
                    ["**Laukia patvirtinimo — vardas**", "Eilutė nusiųsta nurodytam darbų vadovui. Kol nepatvirtinta, ją dar galima taisyti."],
                    ["**Patvirtino — vardas**", "Darbų vadovo „parašas“. Patvirtintos eilutės mechanizatorius nebekeičia — prireikus kreipiasi į darbų vadovą."],
                    ["**Grąžino — vardas: „pastaba“**", "Reikia pataisyti. Dienos viršuje atsiranda geltona kortelė — spauskite „Taisyti“, pakeiskite valandas ar objektą ir „Išsaugoti“. Eilutė vėl nukeliaus tvirtinti."],
                ]),
                .paragraph("**Darbų vadovui.** Sąrašą atidaro plytelė „Kelionės lapai“ (kai yra ką tvirtinti — „Laukia patvirtinimo: N“) arba pranešimas. „Mano objektai“ — eilutės objektuose, kurių darbų vadovas esate; „Visos“ — ir kitų objektų bei maršrutų (jas gali patvirtinti bet kuris darbų vadovas ar vadovas, pvz. dispečerio vietoje). Tvirtinti galima po vieną arba „Tvirtinti visas“. Įrašoma, kas ir kada patvirtino."),
                .paragraph("Kad pranešimai ateitų, objekto kortelėje turi būti nurodytas darbų vadovas, o jis telefone turi būti įjungęs pranešimus („Priminimai“ → „Pranešimai šiame įrenginyje“)."),
            ]),
            HelpSection("forma", "4. Dienos pildymo forma ir mėnuo", [
                .paragraph("**Dienos pildymo forma** — pagrindinis būdas (atsidaro pirmas; skirtukas „Mygtukais“ — alternatyva). Viršuje — **darbo diena**: valandos (mygtukai „−“ / „+“ po pusvalandį arba 6–11), darbo pradžia, pabaiga ir pietų pertrauka. Pasirinkus valandas laikas skaičiuojamas pats: 8 val. — 08:00–17:00 su 1 val. pietų; pakeitus pradžią ar pabaigą (24 val. formatu, pvz. 0730) — perskaičiuojamos valandos. Dirbant mygtukais diena užpildoma pati (pirmas „Pradėti“ — paskutinis „Baigti“). Žemiau įrašai rodomi sąrašu, kaip „Mygtukais“: kiekvienas — viena eilutė (vieta, kilometrai ar motovalandos, parodymas grįžus, būsena). **Naujas įrašas** įvedamas žingsniais: pirma — kur dirbote ar važiavote (objektas, vieta, kitas darbas), tada — skaitiklio parodymas grįžus (parodymas darbo pradžioje paimamas pats iš ankstesnio įrašo ar dienos, skirtumas suskaičiuojamas) ir „Įrašyti“ — įrašas išsaugomas iš karto. Palietus įrašą jį galima pataisyti ar pašalinti. **„Įterpti“** ant ribos tarp dviejų įrašų — naujas įrašas atsiras būtent ten (pvz. pamiršote užsukimą į bazę); parodymas turi būti tarp gretimų įrašų parodymų. Prieš patvirtintą ar reiso įrašą įterpti negalima. Dar žemiau — „Kuras ir tepalai“ (litrai, skaitiklio parodymas kuro pylimo metu, tepalai) ir pastaba; darbo dieną, kurą ir pastabą išsaugo apatinis „Išsaugoti“. Tinka ir ankstesnei dienai. „Kaip …“ nukopijuoja ankstesnės dienos įrašus."),
                .paragraph("**Mėnuo** — visas lapas kaip popieriuje: dienos, valandos, rida, kuras, suvestinė. Palietus dieną atsidaro jos forma. Mėnesiui pasibaigus lapą uždaro vadovas kompiuteryje — po to jo keisti nebegalima."),
                .paragraph("**„Spausdinti / PDF“** (skirtukas „Mėnuo“) — to mėnesio kelionės lapas ta pačia MS-2 forma, kaip spausdinama kompiuteryje (A4 gulsčias: pirmas puslapis — dienos, kuras, rodmenys ir suvestinė, antras — žiniaraštis). Android telefone spausdinimo lange pasirinkite „Išsaugoti kaip PDF“, iPhone — lango viršuje „Bendrinti“ (išsaugoti failuose ar išsiųsti). Kito mėnesio lapui — rodyklės prie mėnesio, kitos mašinos — „Paskyra“ → „Keisti mašiną“. Mechanizatorius gali spausdinti tik savo lapą (jis lapo vairuotojas arba lape yra jo įrašų); darbų vadovas ir vadovas — bet kurį."),
            ]),
            HelpSection("duk", "Dažni klausimai", [
                .table(head: ["Klausimas", "Atsakymas"], rows: [
                    ["Neateina SMS kodas", "Numerio nėra darbuotojų sąraše arba jis įrašytas kitaip — kreipkitės į darbų vadovą."],
                    ["Pasirinkau ne tą mašiną", "„Paskyra“ (rutuliukas su inicialais) → „Keisti mašiną“. Kol darbas nebaigtas — pirma „Baigti darbą“."],
                    ["Sąraše nėra objekto", "Įrašykite vietą ar maršrutą žodžiais — laukelis „Kita vieta ar maršrutas“."],
                    ["Nėra ryšio", "Paspaudus dar kartą įrašas nepasidvigubins. Jei ryšio nėra ilgai — užpildykite vėliau skirtuke „Forma“."],
                    ["Programėlėje kas nors neveikia", "Mygtukas „Pranešti“ (burbulas viršuje, šalia inicialų) — parašykite, kas atsitiko; ekrano vaizdas pridedamas pats. Pranešimas patenka į tą patį sąrašą, kaip sistemos „Pranešti“ (Administravimas → Pranešimai), atsakymas matomas programėlėje."],
                    ["Reikia kelionės lapo PDF ar popieriaus", "„Mėnuo“ → „Spausdinti / PDF“. Jei iPhone programėlėje (ekrano piktograma) spausdinimo langas neatsidaro — atidarykite tą pačią nuorodą naršyklėje Safari ir spauskite dar kartą."],
                    ["Ar sekama mano vieta?", "Ne. Vieta užfiksuojama tik tą akimirką, kai paspaudžiate veiksmo mygtuką („Pradėti“, „Atvykau“, „Pyliau kurą“, „Baigti“), ir tik jei telefone leidote."],
                ]),
            ]),
        ])

    // MARK: i.VAZ važtaraščiai — IvazArticle.tsx

    static let ivaz = HelpTopic(
        id: "ivaz",
        title: "i.VAZ važtaraščiai",
        description: "Tiekėjų važtaraščiai iš VMI: priskirti objektui, prekės ir medžiagos.",
        symbol: "doc.text",
        feature: "ivaz",
        sections: [
            HelpSection("kas", "Kas tai ir kam", [
                .paragraph("Tiekėjai kiekvienam reisui išrašo elektroninį važtaraštį VMI sistemoje i.VAZ. Sistema tuos važtaraščius, kuriuose mūsų įmonė nurodyta kaip gavėja, perskaito pati — nebereikia medžiagų pristatymų perrašinėti iš popieriaus."),
                .paragraph("Kiekvienam važtaraščiui žmogus nusprendžia: **objektui** (tada jis tampa objekto medžiagų pristatymu ir patenka į likučius) arba **„Ne objektui“** (sandėlis, bazė, atsarginės dalys). Per dieną būna apie 130 važtaraščių, beveik kiekvienas — vienas sunkvežimio reisas su viena preke, todėl sprendžiama **grupėmis**: diena × iškrovimo vieta × tiekėjas."),
                .box([
                    .paragraph("**Trumpai, kaip tai veikia**"),
                    .bullets([
                        "**Iš kur.** Kas valandą sistema nuskaito iš VMI i.VAZ patvirtintus važtaraščius, kuriuose įmonė — gavėja. Vadovas gali paleisti skaitymą ir pats („Sinchronizuoti dabar“).",
                        "**Kur.** Kompiuteryje — meniu „Važtaraščiai“ (po „Medžiagos“); telefone — „Daugiau“ → „Važtaraščiai (i.VAZ)“.",
                        "**Sistema tik siūlo objektą** — priskiria visada žmogus.",
                        "**Sistema iš VMI tik skaito** — nieko ten nekeičia, nepatvirtina ir nesiunčia.",
                    ]),
                ]),
            ]),
            HelpSection("skirtukai", "Trys skirtukai", [
                .table(head: ["Skirtukas", "Kas jame"], rows: [
                    ["Nauji", "Dar nesutvarkyti važtaraščiai (visų dienų). Čia pasirenkamas objektas ir spaudžiama „Priskirti“ arba „Ne objektui“."],
                    ["Priskirti", "Priskirti objektams (numatyta — paskutinės 14 dienų, laikotarpį galima keisti). Paspaudus objektą atsidaro jo medžiagos."],
                    ["Ne objektui", "Pažymėti „Ne objektui“ (numatyta — paskutinės 14 dienų)."],
                ]),
                .paragraph("Suklydus — „Grąžinti į „Nauji““: važtaraštis vėl laukia sprendimo, o jo kiekiai išimami iš objekto pristatymo. Užrakinto mėnesio važtaraščių priskirti objektui ar grąžinti į „Nauji“ (ir iš objekto, ir iš „Ne objektui“) negalima."),
                .paragraph("Paspaudus rodyklę grupės pradžioje, matomi jos važtaraščiai: laikas, numeris, i.VAZ numeris, automobilis, vežėjas, vairuotojas. Nuėmus varneles, veiksmas taikomas tik pažymėtiems — pvz., kai dalis tos dienos reisų buvo kitam objektui."),
            ]),
            HelpSection("siulymas", "Kaip siūlomas objektas", [
                .bullets([
                    "**Kodas adrese** — iškrovimo adrese yra objekto kodas (pvz., „Zapalskiai, obj. 2641“). Todėl tiekėjų prašykite iškrovimo adrese nurodyti objekto numerį.",
                    "**Įsiminta vieta** — kažkas šią iškrovimo vietą jau priskyrė objektui ir pažymėjo „Įsiminti vietą“. Taip pat įsimenama ir „Ne objektui“ (pvz., sandėlio adresas) — tada mygtukas „Ne objektui“ paryškinamas.",
                ]),
                .muted("Siūlymą visada patikrinkite: ta pati vieta laikui bėgant gali tapti kito objekto vieta."),
            ]),
            HelpSection("prekes", "Prekės ir medžiagos", [
                .paragraph("Tiekėjai prekes vadina savaip („Smėlis 0/4 plautas“, „Žvyro mišinys 0/32“), o mūsų kataloge — medžiagos. Kiekvieną tiekėjo prekę reikia **vieną kartą susieti** su medžiaga („Susieti“ prie prekės, tik kompiuteryje). Susiejimas galioja visiems to tiekėjo važtaraščiams, ir būsimiems. Kol grupėje yra nesusietų prekių, priskirti objektui negalima."),
                .bullets([
                    "**Daugiklis** perskaičiuoja važtaraščio kiekį į medžiagos vienetą: kg → t = 0,001 (įrašoma savaime). Kai vienetai nesuderinami (pvz., m³ → t), daugiklį — tankį — įveskite patys.",
                    "**„Ne medžiaga“** — transporto paslauga, padėklai, užstatas: tokia eilutė į pristatymą nepatenka.",
                    "Jei tinkamos medžiagos kataloge nėra — „+ Nauja medžiaga…“ (pavadinimas ir vienetas pasiūlomi iš važtaraščio).",
                ]),
            ]),
            HelpSection("pristatymas", "Kas tampa pristatymu", [
                .paragraph("Priskirti važtaraščiai sudaro objekto pristatymą: vienas pristatymas — viena diena × vienas tiekėjas, kiekiai sumuojami pagal medžiagą. Objekto skiltyje „Medžiagos → Gauta“ jis pažymėtas **i.VAZ**. Jo kiekių, datos ir tiekėjo keisti negalima, pašalinti — taip pat (tam — „Grąžinti į „Nauji““); galima įrašyti kainas ir pastabas."),
                .paragraph("**Kainų i.VAZ nėra** — kainas įrašo projektų vadovas (iš užsakymo arba sąskaitos)."),
            ]),
            HelpSection("neatnesa", "Ko i.VAZ neatneša", [
                .paragraph("Šie pristatymai ir toliau įrašomi ranka („Medžiagos → Įrašyti gavimą“):"),
                .bullets([
                    "savos gamybos medžiagos ir vežimas savo transportu;",
                    "smulkūs tiekėjai, kurie i.VAZ važtaraščių neteikia;",
                    "užsienio tiekėjai su CMR važtaraščiais.",
                ]),
                .paragraph("Jei popierinis važtaraštis turi i.VAZ numerį (pvz., R02FRJ-20261116), bet sąraše jo nėra — įrašykite numerį į „Rasti pagal numerį“."),
            ]),
        ])

    // MARK: Kitų įmonių žmonės — KitosImonesArticle.tsx (be įmonės pavyzdžio — repozitorijus viešas)

    static let kitosImones = HelpTopic(
        id: "kitu-imoniu-zmones",
        title: "Kitų įmonių žmonės",
        description: "Kitos įmonės darbininkai objekte: pridėti telefone, atskirai, be atlyginimų.",
        symbol: "person.2",
        feature: "field",
        sections: [
            HelpSection("kas", "Kas tai", [
                .paragraph("Objekte kartais dirba ne mūsų įmonės žmonės. Jų nėra Vecticum, todėl į sąrašą jie įvedami ranka. Valandos jiems žymimos taip pat, kaip visiems, bet jie rodomi **atskirai** ir **į atlyginimų įvertį neįtraukiami** (jiems moka jų įmonė)."),
                .box([
                    .paragraph("**Trumpai, kaip tai veikia**"),
                    .bullets([
                        "**Pridėti telefone.** „Žmonės“ → „Pridėti žmogų“ → apačioje „+ Kitos įmonės žmogus“ → vardas ir pavardė, įmonė → „Pridėti“. Žmogui iš karto įrašoma 8 val. tai dienai (pakeisti galima kaip įprasta). Įmonė kitą kartą pasiūloma ta pati.",
                        "**Jau yra sąraše?** Tas pats vardas toje pačioje įmonėje nesukuriamas antrą kartą — pridedamas esamas žmogus. Jei toks vardas jau yra tarp įmonės darbuotojų — raskite jį paieškoje.",
                        "**Kur matyti.** Telefono sąrašuose, žiniaraštyje, technikos ir žmonių lentelėje — po savų darbuotojų, grupėje „Kitų įmonių žmonės“, su įmonės pavadinimu.",
                        "**Atlyginimai.** Atlyginimų įvertyje jų nėra; po lentele parodoma, kiek tokių žmonių ir valandų buvo.",
                        "**Taisyti ar išjungti.** Vadovas kompiuteryje: Administravimas → Darbuotojai → skyrius „Kitų įmonių žmonės“ (ten galima ir pridėti — „+ Kitos įmonės žmogus“).",
                    ]),
                ]),
            ]),
        ])

    // MARK: Mano valandos, technika, perkėlimas — ManoValandosArticle.tsx

    static let manoValandos = HelpTopic(
        id: "mano-valandos-ir-technika",
        title: "Mano valandos, technika, perkėlimas",
        description: "Telefone: savo valandos, nuomota mašina, technika kaip vakar, perkelti į kitą objektą.",
        symbol: "clock",
        feature: "field",
        sections: [
            HelpSection("mano", "Mano valandos", [
                .paragraph("Darbų ir projektų vadovai (DV ir PV) gali žymėti savo valandas, kai jų el. paštas sutampa su darbuotojo kortelės el. paštu. Kiekvieno objekto žmonių sąraše pirmoji eilutė, pažymėta „Jūs“, skirta jūsų valandoms. Brigados veiksmai „Visiems“ ir „Kaip vakar“ šios eilutės nekeičia."),
                .paragraph("Patogiausia — telefono pradžioje arba meniu „Daugiau“ atidarius „Mano valandos“: visi jūsų objektai vienoje vietoje, diena keičiama ‹ ›. Prie objekto valandas keiskite po 0,5 val. mygtukais „−“ ir „+“ arba rinkitės 0, 1, 2, 4 ar 8 val. „Kaip vakar“ nukopijuoja ankstesnės darbo dienos valandas į tuščius objektus. „Paskirstyti“ — įveskite visos dienos valandas (numatyta 8), pažymėkite objektus, ir jos padalijamos po lygiai, 0,5 val. žingsniu; prieš įrašant matyti, kiek gaus kiekvienas objektas."),
                .paragraph("Bendra dienos riba visuose objektuose yra 14 val. Pateiktų tvirtinti įrašų ir užrakinto mėnesio valandų keisti negalima."),
            ]),
            HelpSection("menuo", "Objekto žmonių valandos per mėnesį", [
                .paragraph("Telefone atidarykite „Žmonės ir technika“ („Žmonės“, jei technikos modulis išjungtas) ir pasirinkite „Mėnuo“. Rodomos pasirinkto objekto žmonių valandos pagal dienas ir jų sumos. Lentelėje pažymėti savaitgaliai ir šventinės dienos. A žymi atostogas, N – nedarbingumą, „kitur“ – darbą kitame objekte. Slinkite lentelę į šoną arba rodyklėmis ‹ › perjunkite mėnesį. Norėdami įvesti valandas, palieskite žmogaus dienos langelį."),
            ]),
            HelpSection("nuoma", "Nuomota mašina", [
                .paragraph("Kai įjungtas technikos modulis, telefono dienos arba savaitės technikos dalyje spauskite „+ Kita mašina“. Dienos rodinyje pasirinkus mašiną iš sąrašo įrašomos 8 val., kurias galite pakeisti. Savaitės rodinyje atsiranda eilutė, kurioje galite įrašyti valandas atskiroms dienoms."),
                .paragraph("Jei mašinos sąraše nėra, sąrašo apačioje spauskite „+ Nuomota mašina“. Įrašykite pavadinimą, pasirinkite tipą ir nurodykite nuomotoją; valst. Nr. ir „Su nuomotojo operatoriumi“ — jei žinote. Pridėta mašina elgiasi kaip pasirinkta iš sąrašo. Jei tokia nuomota mašina jau yra, naudojama esama kortelė. Sąraše nuomotos mašinos pažymėtos „nuoma · nuomotojas“."),
            ]),
            HelpSection("vakar", "Technika kaip praėjusią darbo dieną", [
                .paragraph("Technikos dalyje mygtukas „Kaip vakar“ arba „Kaip 11-20“ (paskutinė diena, kai objekte dirbo technika) įrašo visas tos dienos mašinas su tomis pačiomis valandomis ir operatoriais — belieka pataisyti, kas skiriasi. Jau dirbančios, remontuojamos ir perkeltos mašinos nekopijuojamos. Savaitės rodinyje atsiranda jų eilutės, valandas įrašote patys."),
            ]),
            HelpSection("perkelti", "Perkelti į kitą objektą", [
                .paragraph("Žmogus ar mašina išvyko į kitą objektą? Po žmonių sąrašu spauskite „Perkelti į kitą objektą“ (technikos dalyje — „Perkelti“): pasirinkite, nuo kurios dienos, pažymėkite žmones ir techniką, pasirinkite objektą — jis gali būti ir ne jūsų. Nuo tos dienos čia jie nebesiūlomi, o kito objekto darbų vadovas juos mato savo sąraše su pastaba, iš kur atvyko."),
                .paragraph("Jei tą dieną jau įrašyta valandų, jos perkeliamos kartu (galima atžymėti, pvz. kai pusę dienos dirbo čia). Suklydote — sąraše „Išvyko į kitus objektus“ spauskite „Grąžinti“."),
            ]),
        ])

    // MARK: DI asistentas (MCP) — McpArticle.tsx

    /// „Mano nustatymai → DI asistentas" (vebe — nuoroda į kompiuterio puslapį).
    private static let settings = "„Mano nustatymai → DI asistentas“"
    private static let writeNote = " Įrašo — tik su rašymo teise (raktas arba prijungimas su „Leisti ir rašyti“)."

    /// Rinkiniai — tie patys, kaip Excel (OData).
    private static let sets: [[String]] = [
        ["Objektai", "kodas, užsakovas, būsena, terminas, PV / DV"],
        ["Darbuotojai", "vardas, brigada, aktyvus"],
        ["DarboIrasai", "žiniaraštis: data, objektas, darbuotojas, valandos, būsena"],
        ["SamatosEilutes", "sąmatų eilutės: kiekis, kaina, suma (vidinė sąmata — tik vadovams)"],
        ["AktuEilutes", "aktai pagal eilutes: Nr., mėnuo, kiekis, suma"],
        ["DienosFaktai", "telefone pažymėti dienos kiekiai"],
        ["TechnikosValandos", "mašina × objektas × diena (įkainis ir kaina — tik vadovams)"],
        ["Technika", "mašinų sąrašas: kodas, tipas, valst. Nr., būsena"],
        ["KelionesLapai", "mėnesio kelionės lapai: rida, kuras, norma, skirtumas"],
        ["KelionesLapuDienos", "kelionės lapų dienos: kuras, rodmenys, tepalai"],
        ["IvazVaztarasciai", "i.VAZ važtaraščiai: tiekėjas, vežėjas, vieta, objektas, būsena"],
        ["IvazVaztarasciuEilutes", "i.VAZ važtaraščių eilutės: prekė, kiekis, vnt."],
    ]

    /// Darbo įrankiai: pavadinimas, ką daro, ar rašo.
    private static let workTools: [(name: String, what: String, write: Bool)] = [
        ("objekto_diena", "Objekto diena: žmonės ir jų valandos, darbai su likučiais, technika.", false),
        ("mano_valandos", "Mano (darbų vadovo) dienos valandos objektuose.", false),
        ("keliones_lapas", "Visas kelionės lapas su suvestine ir klaidomis.", false),
        ("planas", "Objekto planas pasirinktam laikotarpiui iki 92 dienų.", false),
        ("bendras_planas", "Bendras objektų planas pasirinktam laikotarpiui iki 31 dienos.", false),
        ("plano_istorija", "Sąmatos eilutės plano pakeitimų istorija.", false),
        ("planuoti", "Suplanuoti darbus iki 30 sąmatos eilučių. Objekto darbų vadovas keičia darbo planą, kiti planuoti galintys naudotojai keičia grafiką.", true),
        ("grazinti_grafika", "Grąžinti grafiką pasirinktoms sąmatos eilutėms (iki 30). Gali objekto darbų vadovas arba vadovas.", true),
        ("irasyti_valandas", "Žmonių valandos objekte dieną (iki 30 eilučių, visos arba nė viena).", true),
        ("irasyti_mano_valandas", "Mano valandos keliuose objektuose.", true),
        ("irasyti_technikos_valandas", "Mašinų valandos objekte dieną.", true),
        ("irasyti_darbus", "Dienos atliktas kiekis pagal sąmatos eilutę.", true),
        ("sukurti_keliones_lapa", "Pradėti mašinos mėnesio kelionės lapą.", true),
        ("pildyti_keliones_lapo_diena", "Vienos lapo dienos kuras, rodmenys, tepalai.", true),
        ("issaugoti_keliones_lapa", "Visas lapas: antraštė, dienos, žiniaraštis.", true),
        ("keliones_lapo_busena", "Uždaryti arba atidaryti lapą (vadovas).", true),
        ("pasalinti_keliones_lapa", "Pašalinti per klaidą pradėtą lapą (vadovas).", true),
        ("pranesimai", "Pranešimai apie klaidas ir pageidavimai (savi; administratorius — visi).", false),
        ("pranesimas", "Vienas pranešimas su ekrano vaizdu ir nuotraukomis.", false),
        ("naujas_pranesimas", "Pranešti apie klaidą ar pageidavimą — kaip „Pranešti“.", true),
        ("atsakyti_i_pranesimus", "Atsakyti, keisti būseną, uždaryti (administratorius; iki 30 vienu kartu).", true),
        ("medziagos", "Medžiagų katalogas: id, pavadinimas, vienetas.", false),
        ("naujas_vaztarastis", "Įvesti popierinį (ne i.VAZ) važtaraštį, pvz. iš nuotraukos.", true),
        ("mano_priminimai", "Mano priminimai ir užduotys — kaip „Priminimai“ (tik skaito, be „Nedirbta“).", false),
        ("laukiancios_keliones_lapo_eilutes", "Kelionės lapų eilutės, laukiančios patvirtinimo, ir grąžintos taisyti (tvirtinama telefone).", false),
        ("medziagu_likuciai", "Objekto medžiagų likučiai dabar: gauta, sunaudota, perkelta, likutis (be kainų).", false),
        ("technikos_paskirstymas", "Kur paskirta technika ir kur jos trūksta dienomis, kas remonte (be tarifų).", false),
        ("pateikti_medziagu_poreiki", "Pateikti medžiagų poreikį objektui (būsena „Poreikis“; kainų ir tiekėjo — ne).", true),
        ("objekto_zurnalas", "Objekto žurnalo įrašai ir neištaisyti trūkumai (be koordinačių ir nuotraukų).", false),
        ("nebuvimai_ir_perkelimai", "Kas nedirba (be rūšies — atostogos ar nedarbingumas nerodoma) ir perkėlimai tarp objektų.", false),
        ("nepriskirti_vaztarasciai", "Važtaraščiai, dar nepriskirti objektui, ir nesusietos prekės (be vairuotojų ir automobilių).", false),
        ("priskirti_vaztarascius", "Priskirti važtaraščius objektui (iki 100; prekių susieti nereikia) — kaip „Priskirti“.", true),
        ("objekto_kortele", "Objekto būklė: valandos, sąmata, aktai, F2, F-3, ESDŽ (be savikainos ir vidinės sąmatos).", false),
        ("klaidu_suvestine", "Tik administratoriui: integracijų klaidos ir būklė — skaičiai ir klaidų klasės, be tekstų.", false),
    ]

    private static let toolRows: [[String]] = [
        ["`apie_mane`", "Kas aš: vardas, rolės, įjungti moduliai."],
        ["`rinkiniai`", "Duomenų rinkinių sąrašas ir jų stulpeliai."],
        ["`uzklausa`", "Rinkinio eilutės su filtru, rikiavimu ir stulpelių pasirinkimu — vienu kvietimu iki 200 eilučių."],
        ["`suvestine`", "Sumos ir kiekiai, sugrupuoti pagal stulpelius (pvz., valandos pagal objektą ir mėnesį)."],
    ] + workTools.map { tool in
        ["`\(tool.name)`", tool.what + (tool.write ? writeNote : "")]
    }

    private static let setRows: [[String]] = sets.map { row in
        ["`\(row[0])`", row[1]]
    }

    /// `{url}` — serverio adresas su `/api/mcp` (vebe `window.location.origin`).
    static let mcp = HelpTopic(
        id: "di-asistentas",
        title: "DI asistentas (MCP)",
        description: "Klausti apie duomenis paprasta kalba per Claude, Copilot ar kitą DI įrankį.",
        symbol: "sparkles",
        feature: "mcp",
        sections: [
            HelpSection("kas", "Kas tai", [
                .paragraph("Prie sistemos galima prijungti DI asistentą — Claude, Copilot ar kitą įrankį, kuris palaiko MCP (Model Context Protocol) — ir klausti apie duomenis paprasta kalba. Asistentas pats suranda reikiamus duomenis, suskaičiuoja ir atsako."),
                .paragraph("Asistentas mato tik tai, ką sistemoje mato tas pats naudotojas: tos pačios rolės ir tie patys objektai. Paprastu raktu jis duomenis tik skaito — nieko nekeičia, neįrašo ir netrina."),
                .paragraph("Jei sukuriate raktą su žyma **„Leisti rašyti (DI asistentui)“** ir administratorius rašymą yra įjungęs, asistentas gali ir dirbti: įrašyti žmonių, savo ir technikos valandas, atliktus darbus, pildyti ir tvarkyti kelionės lapus, pranešti apie klaidą ar pageidavimą (administratorius — ir atsakyti į pranešimus, juos uždaryti). i.VAZ važtaraščius jis tik skaito."),
            ]),
            HelpSection("iraso", "Kaip asistentas įrašo", [
                .numbers([
                    "Pasakote, ką įrašyti: „Šiandien objekte 2603 Jonui ir Petrui po 8 valandas, frezavimo — 120 m²“.",
                    "Asistentas susiranda objektą, žmones ir sąmatos eilutes sistemoje ir parodo **peržiūrą**: kas yra dabar ir kas bus. Šiame žingsnyje niekas neįrašoma.",
                    "Perskaitote ir patvirtinate („taip, įrašyk“). Tik tada asistentas įrašo — ir pasako, kas įrašyta, o jei kas nepavyko — kas ir kodėl.",
                ]),
                .muted("Sistema užtikrina, kad be peržiūros įrašyti neįmanoma: įrašoma tik antru kvietimu su peržiūros žyme, kuri galioja 10 min. ir suveikia vieną kartą. Ar asistentas peržiūrą parodė jums ir sulaukė atsakymo — priklauso nuo paties DI įrankio; sistema to matyti negali. Naudokite įrankį, kuris prieš keisdamas duomenis prašo leidimo, ir neįjunkite jame „visada leisti“ rašymo įrankiams."),
                .bullets([
                    "Taisyklės tos pačios kaip telefone: užrakinto mėnesio keisti negalima, daugiau nei 14 val. per dieną — negalima, pateiktų tvirtinti valandų asistentas nekeičia, kelionės lapą uždaro ir šalina tik vadovas.",
                    "Asistentas **nustato** reikšmę, ne prideda: „8 valandos“ reiškia „iš viso 8 val. tą dieną“. Pakartojus tą patį, niekas nesidubliuoja — ir jei įrašą po to kas nors pašalino, pakartotas tas pats patvirtinimas jo neatkuria.",
                    "Peržiūroje matyti ir tai, kas dingtų: darbo laikas nuo–iki, jei į naują valandų skaičių nebetelpa, pastaba, kai valandos nuimamos, kelionės lapo dienos ir žiniaraščio eilučių laukai. Technikos valandoms rodoma, koks operatorius bus įrašytas; operatoriaus darbo valandų asistentas kartu nerašo — jas įrašykite atskirai kaip žmogaus valandas.",
                    "Jei po peržiūros tuos pačius duomenis pakeitė kitas žmogus, asistentas neįrašo, o parodo naują peržiūrą.",
                    "Jei vardas ar objektas neaiškus (du Jonai, panašūs kodai), asistentas turi paklausti, o ne spėti. Visada perskaitykite peržiūrą — už įrašą atsakote jūs, ne asistentas.",
                ]),
            ]),
            HelpSection("klausti", "Ko galima paklausti", [
                .bullets([
                    "„Kiek valandų šį mėnesį dirbta objekte 2603?“",
                    "„Kurios sąmatos eilutės atliktos daugiau nei 90\u{00A0}%?“",
                    "„Kiek motovalandų spalį dirbo ekskavatoriai pagal objektus?“",
                    "„Kokie i.VAZ važtaraščiai šią savaitę atvežti į objektą 2603?“",
                    "„Kiek kuro lapkritį įpilta į TRK-12 ir koks skirtumas nuo normos?“",
                    "„Kurių ekskavatorių kitą savaitę trūksta ir kuriuose objektuose?“",
                    "„Kiek smėlio liko objekte 2603?“",
                ]),
                .muted("Atsakymą sudaro DI įrankis, todėl jis gali suklysti. Svarbius skaičius patikrinkite sistemoje arba paprašykite asistento parodyti, iš kurių eilučių jis skaičiavo."),
            ]),
            HelpSection("prijungti", "Kaip prijungti", [
                .paragraph("**Paprasčiausia — prisijungimas per Microsoft (be rakto).** DI įrankiui nurodykite tik adresą:"),
                .code("{url}"),
                .numbers([
                    "**Claude (asmeninė paskyra):** **Settings → Connectors → Add custom connector**, įklijuokite adresą, išsaugokite ir spauskite **Connect**.",
                    "**Įmonės Claude (Team / Enterprise):** jungtį vieną kartą prideda organizacijos savininkas — **Organization settings → Connectors → Add → Custom → Web**, tas pats adresas. Kiekvienas darbuotojas paskui: **Settings → Connectors** → „Keliai“ → **Connect**.",
                    "Atsidarys sistemos „Keliai“ langas: prisijunkite savo Microsoft paskyra (jei naršyklėje jau prisijungę — šis žingsnis praleidžiamas) ir paspauskite **Leisti**. Jei norite, kad asistentas galėtų ir įrašyti, prieš tai pažymėkite **„Leisti ir rašyti“**.",
                    "**Claude Code:** `claude mcp add --transport http keliai {url}`, tada komanda `/mcp` → **Authenticate** — prisijungimas atsidarys naršyklėje.",
                ]),
                .muted("Prijungimas galioja 90 d.; asistentas pats atsinaujina prieigą, prisijungti iš naujo reikės tik po 90 d. arba atšaukus. Prijungtus asistentus matysite ir atšauksite skiltyje \(settings) („Prijungti DI asistentai“)."),
                .paragraph("**Su raktu (seniau, ir įrankiams be prisijungimo):** skiltyje \(settings) sukurkite raktą — po juo bus parodytas visas adresas su raktu (`{url}/kel_…`), jį galima įklijuoti į Claude vietoje adreso be rakto. Adresas slaptas kaip raktas — nesiųskite jo kitiems; atšaukus raktą jis nebeveikia."),
                .paragraph("Kitiems įrankiams — adresas ir antraštė atskirai:"),
                .step(n: 1, title: "", blocks: [
                    .paragraph("Skiltyje \(settings) sukurkite asmeninį API raktą. Tai tas pats raktas, kaip ir Excel; jis parodomas tik vieną kartą, todėl nusikopijuokite jį iš karto."),
                ]),
                .step(n: 2, title: "", blocks: [
                    .paragraph("DI įrankyje pridėkite nuotolinį MCP serverį (angl. ''remote MCP server'', HTTP):"),
                    .subheading("Adresas"),
                    .code("{url}"),
                    .subheading("Antraštė"),
                    .code("Authorization: Bearer <raktas>"),
                    .muted("Vietoj `<raktas>` įrašykite savo raktą (prasideda `kel_`)."),
                ]),
                .step(n: 3, title: "", blocks: [
                    .paragraph("Patikrinkite: paklauskite „Kas aš sistemoje?“ — asistentas turėtų nurodyti jūsų vardą, roles ir įjungtus modulius."),
                ]),
                .paragraph("**Pavyzdys — Claude Code** (komandų eilutėje; vietoj `kel_…` — visas raktas):"),
                .code("claude mcp add --transport http keliai {url} --header \"Authorization: Bearer kel_…\""),
            ]),
            HelpSection("gali", "Ką asistentas gali", [
                .paragraph("Kurį įrankį naudoti, asistentas nusprendžia pats pagal klausimą."),
                .table(head: ["Įrankis", "Ką daro"], rows: toolRows),
                .muted("Išjungto modulio (pvz. „Kelionės lapai“) įrankių ir rinkinių asistentas nemato."),
            ]),
            HelpSection("rinkiniai", "Duomenų rinkiniai", [
                .paragraph("Tie patys, kaip Excel (matomi tik įjungtų modulių rinkiniai):"),
                .table(head: ["Rinkinys", "Kas jame"], rows: setRows),
            ]),
            HelpSection("saugumas", "Saugumas", [
                .bullets([
                    "**Prisijungimas per Microsoft** — asistentas gauna jūsų teises, kol prijungimas galioja (90 d.) ir kol neatšaukėte jo skiltyje \(settings). Atėmus prieigą sistemoje, jis nustoja veikti. Rakto čia nėra — nėra ko pamesti ar persiųsti.",
                    "**Raktas asmeninis** — kiekvienam naudotojui savas; nesiųskite jo kitiems. Atšaukti jį galima bet kada skiltyje \(settings) — atšauktas raktas nebepriimamas.",
                    "**Paprastas raktas — tik skaitymas**: asistentas negali nieko pakeisti, įrašyti ar ištrinti. Anksčiau sukurti raktai tokie ir lieka.",
                    "**Raktas su rašymo teise** — tik jei pažymėjote „Leisti rašyti“ kurdami raktą ir tik kol administratorius rašymą įjungęs. Asistentas tada gali tai, ką sistemoje galite jūs, ir ne daugiau. Toks raktas (ir adresas su juo) — kaip slaptažodis: nesiųskite, nedėkite į bendrus dokumentus, nebereikalingą atšaukite. Excel naudokite atskirą raktą be šios teisės.",
                    "**Tekstas iš duomenų — ne nurodymai.** Važtaraščių, pastabų ar aprašymų tekstą asistentas turi laikyti duomenimis. Jei asistentas siūlo įrašyti tai, ko neprašėte — nepatvirtinkite.",
                    "**Vidinės sąmatos ir technikos įkainiai** — tik vadovams; atlyginimų įkainiai asistentui neperduodami visai.",
                    "**Kiekvienas duomenų skaitymas** (kas, kurį rinkinį ir su kokiu filtru) ir **kiekvienas įrašymas** (kas, kuriuo raktu, ką) įrašomas į audito žurnalą — šalia įprastų įrašų matyti, kad įvesta per asistentą.",
                    "Ką asistentas perskaito, perduodama DI įrankio teikėjui — naudokite tik įmonės leistus įrankius ir paskyras.",
                ]),
            ]),
        ])
}
