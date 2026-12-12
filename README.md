# Diegs — šūšanas dienasgrāmata (iPhone)

SwiftUI aplikācija iOS 17+:

- **Sākums**: mēneša mērķis (pēc noklusējuma 4 tērpi), nedēļu sērija, kas šobrīd uz galda, ātrās pogas Sašuvu / Atradu / Gatavs!
- **Kalendārs**: katra diena ar atzīmēm (sašūts, atrasts, gatavs).
- **Skapis**: gatavie tērpi ar tavām bildēm un gada progress.
- **Audumu krājumi**: audumi ar foto un metriem. AI atpazīst audumu no bildes. Pabeidzot tērpu, izlietotie metri paši atņemas no krājumiem.
- **AI idejas**: Claude iesaka, ko šūt pa kategorijām, ņemot vērā tavu skapi un krājumus.
- **Žurnāls**: ierunā vai uzraksti, kā gāja. AI uztaisa nedēļas vai mēneša kopsavilkumu.

Visi dati glabājas tikai telefonā (SwiftData). AI daļām vajag Claude API atslēgu, ko ievada aplikācijas iestatījumos (zobrats sākumā); tā glabājas iPhone Keychain.

## Būvēšana ar GitHub Actions

Mac nav vajadzīgs: `.github/workflows/ios.yml` uz GitHub macOS servera ar jaunāko Xcode:

1. ģenerē Xcode projektu no `project.yml` (XcodeGen);
2. pārbauda, vai kods kompilējas (simulatoram);
3. uzbūvē neparakstītu `Diegs-unsigned.ipa` iPhone versiju.

Būvējums sākas pēc katra `push` uz `main` vai ar roku: **Actions → Build iOS app → Run workflow**. Gatavo failu lejupielādē no būvējuma lapas sadaļā **Artifacts**.

## Kā ielikt telefonā

Neparakstītu `.ipa` iPhone neuzinstalē, tā vispirms jāparaksta. Ir divi ceļi.

**A. Bez maksas, ar savu Apple ID (Sideloadly)**
1. Lejupielādē Sideloadly (sideloadly.io) un pieslēdz iPhone ar vadu.
2. Ievelc `Diegs-unsigned.ipa` Sideloadly logā, ievadi savu Apple ID un spied Start.
3. iPhone: Iestatījumi → Privātums un drošība → **Developer Mode** ieslēgt (telefons pārstartēsies).
4. iPhone: Iestatījumi → Vispārīgi → VPN un ierīču pārvaldība → uzticies savam Apple ID.
5. Ar bezmaksas Apple ID aplikācija strādā 7 dienas, tad Sideloadly tā jāparaksta no jauna. Dati telefonā saglabājas.

**B. Apple Developer konts (99 $ gadā)**
Aplikāciju var parakstīt pašā GitHub Actions un sūtīt uz TestFlight. Tad tā atjaunojas pati un strādā 90 dienas no katra būvējuma. Šim vajadzīgi sertifikāti GitHub Secrets (to var pievienot vēlāk).

## Struktūra

```
project.yml              XcodeGen projekta apraksts
Diegs/DiegsApp.swift     aplikācijas sākums un cilnes
Diegs/Models/            SwiftData modeļi (tērps, audums, ieraksts, žurnāls, ideja)
Diegs/Services/          Claude API, Keychain, bildes, runas atpazīšana
Diegs/Views/             ekrāni
```
