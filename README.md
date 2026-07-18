# ✈️ PlaneAlert

![Swift](https://img.shields.io/badge/Swift-5.9-F05138?logo=swift&logoColor=white)
![macOS](https://img.shields.io/badge/macOS-14+-000000?logo=apple&logoColor=white)
![SPM](https://img.shields.io/badge/Swift_Package_Manager-oui-brightgreen)

App macOS native : **5 minutes avant chaque événement de ton Calendrier Apple, un petit
avion traverse l'écran en tirant une banderole avec le nom de l'événement.**

Projet réalisé en hackathon (juillet 2026).

## ⚙️ Fonctionnement

- **Calendrier Apple via EventKit** — couvre les calendriers iCloud, Google et Outlook synchronisés
- **App de barre de menus** — discrète, pas d'icône dans le Dock
- **Overlay transparent** — l'avion et sa banderole survolent toutes les fenêtres (Core Animation)
- **Planification robuste** — `FlightPlanner` calcule les vols à venir, `FlightScheduler` arme
  les timers et déduplique les événements (`dedupKey`) pour éviter les doubles passages

## 🚀 Construire et lancer

```bash
cd PlaneAlert
./scripts/build-app.sh     # build release + Info.plist + signature ad hoc
open build/PlaneAlert.app
```

Au premier lancement, macOS demande l'accès au calendrier — à accorder pour que
l'avion décolle. La signature étant ad hoc, cette autorisation peut être redemandée
après un rebuild (l'identité du code change).

## ✅ Vérifications

```bash
cd PlaneAlert
swift run PlaneAlertChecks
```

Suite de vérifications maison couvrant la logique de planification (calcul des vols,
déduplication, timers).

## 📁 Structure

```
PlaneAlert/
├── Sources/PlaneAlertCore/    # Logique pure : FlightPlanner, FlightScheduler, Models
├── Sources/PlaneAlert/        # App : barre de menus, overlay, animation, CalendarWatcher
├── Sources/PlaneAlertChecks/  # Vérifications exécutables
├── Resources/Info.plist       # Empaquetage .app
└── scripts/build-app.sh       # Build + signature
docs/                          # Spec de design et plan d'implémentation
```
