# PlaneAlert

![Swift](https://img.shields.io/badge/Swift-5.9-F05138?logo=swift&logoColor=white)
![macOS](https://img.shields.io/badge/macOS-14+-000000?logo=apple&logoColor=white)

App macOS native : 5 minutes avant chaque événement de ton Calendrier Apple, un petit
avion traverse l'écran en tirant une banderole avec le nom de l'événement.

Projet réalisé en hackathon (juillet 2026).

## Fonctionnement

L'app lit le Calendrier Apple via EventKit, ce qui couvre les calendriers iCloud,
Google et Outlook synchronisés. Elle vit dans la barre de menus, sans icône dans le
Dock. L'avion et sa banderole sont dessinés dans une fenêtre transparente qui survole
toutes les autres (Core Animation).

Côté planification, `FlightPlanner` calcule les vols à venir et `FlightScheduler`
arme les timers. Une clé de déduplication (`dedupKey`) évite qu'un même événement
déclenche deux passages.

## Construire et lancer

```bash
cd PlaneAlert
./scripts/build-app.sh     # build release + Info.plist + signature ad hoc
open build/PlaneAlert.app
```

Au premier lancement, macOS demande l'accès au calendrier. La signature étant ad hoc,
cette autorisation peut être redemandée après un rebuild, car l'identité du code change.

## Vérifications

```bash
cd PlaneAlert
swift run PlaneAlertChecks
```

Suite de vérifications couvrant la logique de planification : calcul des vols,
déduplication, timers.

## Structure

```
PlaneAlert/
├── Sources/PlaneAlertCore/    # logique pure : FlightPlanner, FlightScheduler, Models
├── Sources/PlaneAlert/        # app : barre de menus, overlay, animation, CalendarWatcher
├── Sources/PlaneAlertChecks/  # vérifications exécutables
├── Resources/Info.plist       # empaquetage .app
└── scripts/build-app.sh       # build + signature
docs/                          # spec de design et plan d'implémentation
```
