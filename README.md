# دُغري (Dughri)

Android helper that opens a Palestinian wallet's USSD menu with the number and amount kept in view.
Reads names from the phone's contacts if allowed (read only; a name is stored only when you save it or transfer to it).
Arabic, right to left, light and dark. No account, no internet permission, never asks for or stores the wallet PIN.

## USSD codes (checked 1 Jan 2027)

| Wallet | Code | Source | Status |
|---|---|---|---|
| Bank of Palestine | `*267#` | bankofpalestine.com, retail > electronic services > digital banking > USSD | official |
| Jawwal Pay | `*110#` | jawwalpay.ps/item-1742116514 (text supplied by the project owner, 29 Dec 2026) | official, Jawwal SIMs only. Menu: 1 friend, 2 merchant (seen on a phone, 1 Jan 2027) |
| Jawwal Pay, Ooredoo SIM | `*268#` | felesteen.news, 30 Aug 2026 | unconfirmed, not a default; offered in Settings, stays marked |
| Jawwal Pay, direct | `*110*1*1*{number}*{amount}#`, `*268*1*{number}*{amount}#` | supplied by the project owner, 1 Jan 2027 | unconfirmed and said to depend on the SIM, so not in the app; the menu is used |
| PalPay, to a friend | `*370*1*1*{number}*{amount}#` | felesteen.news/post/180446, 9 May 2026 | unconfirmed, asks before first use |
| PalPay, to a merchant | `*370*2*{number}*{amount}#` | supplied by the project owner, 1 Jan 2027; no official page found | unconfirmed, asks before first use |

A code may hold `{number}` and `{amount}` for a direct format.

## Build

    flutter pub get
    flutter test
    flutter build apk --release

Building needs the Android SDK. `.github/workflows/apk.yml` builds the APKs on GitHub and checks that
the app has no internet permission. The release build is signed with the debug key of the machine that
builds it. An update installs over an older build only if both used the same key; otherwise the old one
has to be removed first, with its data. Keep the trial key outside this repository. For testing only.

## Not yet verified

Dialing, SIM choice, reading contacts, and the reminder with its copy buttons compile, but have not been run on a phone.
Font: Alexandria, SIL Open Font License (assets/fonts/OFL.txt).
