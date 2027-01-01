# Step — app iOS (IPA via AltStore, senza Xcode)

App iOS nativa Swift/SwiftUI: cammini, chiudi un anello sulla mappa e conquisti
il territorio dentro. Classifica, amici con codice, feed delle conquiste.
Backend Firebase (Auth email/password + Firestore). Bundle ID `it.lorenzo.step`,
iOS 17+.

Come per More: l'IPA si compila su GitHub Actions (runner macOS) e si installa
con AltStore, che lo firma con il tuo Apple ID. Nessun Xcode sul tuo Mac.

## 1. Creare la repository e ottenere l'IPA

1. Su GitHub crea una nuova repository, per esempio `step-ios` (vuota, senza README).
2. Carica **il contenuto** di questa cartella nella radice della repository
   (devono esserci `project.yml`, `Sources/`, `.github/workflows/build-ipa.yml`, ecc.).
   Attenzione: la cartella `.github` è nascosta — se carichi da interfaccia web,
   verifica che ci sia anche lei, altrimenti la build non parte.
3. Fai push su `main` (o vai su **Actions → Build IPA (AltStore) → Run workflow**).
4. A build finita, apri la run e scarica l'artifact **Step-unsigned-ipa**
   (contiene `Step-unsigned.ipa`, resta disponibile 30 giorni).
5. Installa l'IPA con AltStore (+ in My Apps).

Limiti AltStore con Apple ID gratuito: l'app va ri-firmata ogni 7 giorni
(AltStore lo fa in automatico se il computer è raggiungibile) e puoi avere
massimo 3 app sideloadate attive.

## 2. Collegare Firebase (per login e social)

Senza questo passo l'app si installa e si apre, ma mostra la schermata
"Firebase da collegare" invece del login. Per attivarla:

1. Crea un progetto su [Firebase Console](https://console.firebase.google.com)
   e aggiungi un'app iOS con bundle ID `it.lorenzo.step`.
2. Scarica `GoogleService-Info.plist` e mettilo nella cartella `Sources/`
   della repository, poi fai push: la build successiva lo include nell'app.
3. In Firebase: **Authentication → Sign-in method** → abilita **Email/Password**.
4. Crea il database **Firestore** e incolla il contenuto di `firestore.rules`
   nella scheda **Regole**, poi pubblica.

Nota: `GoogleService-Info.plist` contiene gli identificativi del tuo progetto
Firebase (non una password): va committato nella repository perché la build
su GitHub lo includa nell'IPA.

## Struttura

- `Sources/` — codice Swift (App, mappa, tracker GPS, griglia territori, social, store Firestore) e icona
- `project.yml` — definizione progetto per XcodeGen (il `.xcodeproj` viene generato in build, non va committato)
- `firestore.rules` — regole di sicurezza Firestore da incollare in Firebase Console
- `.github/workflows/build-ipa.yml` — build automatica dell'IPA non firmato
- `build_ipa.sh` — alternativa locale se un giorno hai Xcode 26.2+ e XcodeGen (`brew install xcodegen`)

## Limiti noti (prima di una pubblicazione)

- Punteggi e conquiste sono calcolati dal telefono e quindi falsificabili: serve una Cloud Function.
- Mancano eliminazione account, recupero password, rimozione amici e notifiche.
- Il feed filtra le ultime 100 attività globali.
- Le conquiste fallite per assenza di rete non vengono ritentate dopo la chiusura dell'app.
- La mappa carica al massimo 2000 celle per zona.
