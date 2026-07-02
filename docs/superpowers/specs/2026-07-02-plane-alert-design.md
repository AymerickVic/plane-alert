# PlaneAlert — Spec de design

**Date :** 2026-07-02
**Statut :** Validé par l'utilisateur (design conversationnel)

## Objectif

App macOS native : 5 minutes avant chaque événement du Calendrier Apple, un petit
avion traverse l'écran en tirant une banderole affichant le nom de l'événement.

## Décisions validées

| Sujet | Décision |
|---|---|
| Source calendrier | Calendrier Apple via EventKit (couvre iCloud/Google/Outlook synchronisés) |
| Style visuel | Avion + banderole tractée (style avion publicitaire de plage) |
| Forme de l'app | App barre de menus (icône ✈️), pas d'icône Dock (`LSUIElement`) |
| Stack technique | Swift natif (AppKit + EventKit + Core Animation) |
| Délai | Fixe : 5 minutes avant le début de l'événement |

## Architecture

Trois composants, une seule app :

### 1. CalendarWatcher (EventKit)

- Demande l'autorisation d'accès complet au calendrier au premier lancement
  (`NSCalendarsFullAccessUsageDescription` dans Info.plist).
- Charge les événements des prochaines 24 h sur tous les calendriers.
- Programme un `Timer` par événement à `startDate − 5 min`.
- Se resynchronise sur notification `EKEventStoreChanged` (ajout/modif/suppression
  d'événement) et au réveil de veille (`NSWorkspace.didWakeNotification`).

### 2. PlaneOverlay (AppKit + Core Animation)

- `NSWindow` sans bordure, transparente, taille de l'écran principal.
- `ignoresMouseEvents = true` (click-through total), niveau au-dessus des fenêtres
  normales, visible sur tous les Spaces y compris apps plein écran.
- Avion vectoriel volant de gauche à droite dans le tiers supérieur de l'écran,
  banderole derrière lui avec le titre de l'événement, léger balancement vertical.
- Durée ~10 s. La fenêtre est créée au décollage et détruite à l'atterrissage
  (aucune consommation entre deux vols).

### 3. MenuBarController (NSStatusItem)

Menu de l'icône ✈️ :
- « Prochain vol : \<titre\> à \<heure\> » (informatif, désactivé)
- « Tester l'avion » — déclenche une animation de démonstration
- « Lancer au démarrage » — case à cocher (`SMAppService`)
- « Quitter »

## Flux de données

EventKit → événements des prochaines 24 h → Timer à (début − 5 min) → animation
overlay avec le titre → destruction de la fenêtre.

## Cas particuliers

- **Événements journée entière** : ignorés.
- **Événements simultanés** : les avions passent l'un après l'autre (file d'attente).
- **Événement créé à moins de 5 min de son début** : avion immédiat.
- **Mac en veille au moment prévu** : au réveil, resynchronisation ; si l'événement
  est encore imminent (dans les 5 prochaines minutes), l'avion passe.
- **Autorisation refusée** : l'icône barre de menus le signale et propose d'ouvrir
  les Réglages Système (panneau Confidentialité → Calendriers).

## Hors périmètre (volontaire)

- Réglage du délai (fixe à 5 min)
- Sélection des calendriers surveillés (tous)
- Sons
- Multi-écrans (écran principal uniquement)
- Distribution signée / notarisée (usage local, signature ad hoc)

## Packaging

Swift Package Manager + script de bundling qui assemble un `.app` (Info.plist avec
`LSUIElement=true` et la clé d'usage calendrier), signature ad hoc. Installation
par copie dans `/Applications` ou lancement direct.

## Critères de succès

1. L'app compile et se lance, l'icône ✈️ apparaît dans la barre de menus.
2. « Tester l'avion » fait passer un avion avec banderole par-dessus toutes les fenêtres, sans intercepter les clics.
3. Un événement créé dans le Calendrier à T+6 min déclenche le passage de l'avion à T+1 min (soit 5 min avant), avec le bon titre.
4. La modification/suppression d'un événement met à jour le vol programmé.
