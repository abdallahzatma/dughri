# دُغري (Dughri)

Android helper that opens a Palestinian wallet's USSD menu with the number and amount kept in view.
Arabic, right to left, light and dark. No account, no internet permission, never asks for or stores the wallet PIN.

## USSD codes (checked 29 Dec 2026)

| Wallet | Code | Source | Status |
|---|---|---|---|
| Bank of Palestine | `*267#` | bankofpalestine.com, retail > electronic services > digital banking > USSD | official |
| Jawwal Pay | `*268#` | felesteen.news, 30 Aug 2026 (says: from an Ooredoo SIM) | unconfirmed, asks before first use |
| PalPay | none | no published code found | user enters it in Settings |

A code may hold `{number}` and `{amount}` if a direct format is confirmed.

## Build

    flutter pub get
    flutter test
    flutter build apk --release

Building needs the Android SDK. The release build is signed with the debug key, for testing only.

## Not yet verified

The Kotlin bridge (dialing, SIM choice, reminder notification) has not been compiled or run on a device.
Font: Alexandria, SIL Open Font License (assets/fonts/OFL.txt).
