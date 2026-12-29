# دُغري (Dughri)

Android helper that opens a Palestinian wallet's USSD menu with the number and amount kept in view.
Reads names from the phone's contacts if allowed (read only; a name is stored only when you save it or transfer to it).
Arabic, right to left, light and dark. No account, no internet permission, never asks for or stores the wallet PIN.

## USSD codes (checked 29 Dec 2026)

| Wallet | Code | Source | Status |
|---|---|---|---|
| Bank of Palestine | `*267#` | bankofpalestine.com, retail > electronic services > digital banking > USSD | official |
| Jawwal Pay | `*110#` | jawwalpay.ps/item-1742116514 (text supplied by the project owner, 29 Dec 2026) | official, Jawwal SIMs only |
| Jawwal Pay, Ooredoo SIM | `*268#` | felesteen.news, 30 Aug 2026 | unconfirmed, not a default; stays marked if typed in Settings |
| PalPay | none | no published code found | user enters it in Settings |

A code may hold `{number}` and `{amount}` if a direct format is confirmed.

## Build

    flutter pub get
    flutter test
    flutter build apk --release

Building needs the Android SDK. `.github/workflows/apk.yml` builds the APKs on GitHub and checks that
the app has no internet permission. The release build is signed with the debug key of the machine that
builds it, so installing a newer build means removing the old one first. For testing only.

## Not yet verified

Dialing, SIM choice, reading contacts and the reminder notification compile, but have not been run on a phone.
Font: Alexandria, SIL Open Font License (assets/fonts/OFL.txt).
