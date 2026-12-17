# Arc solaire

Cadran Connect IQ perso pour la Garmin epix Pro (Gen 2) 47 mm (compile aussi pour l'Epix 2) : course du soleil en arc (lever, coucher, position du moment), fréquence cardiaque en gros sous l'arc, date, heure en grand, étages montés, pas avec objectif, temps de récupération, batterie. Mode toujours allumé sobre (peu de pixels, léger décalage chaque minute contre le marquage).

Maquette et directions : https://claude.ai/artifact/Ek9tR9teZ3dJCMSJU9K2fs

## Construire

1. Installer Java (`brew install --cask temurin`) et le [SDK Manager Connect IQ](https://developer.garmin.com/connect-iq/sdk/), se connecter avec le compte Garmin, télécharger le dernier SDK et l'appareil **epix Pro (Gen 2) 47 mm** (`epix2pro47mm`, API 5.2).
2. `./build.sh` (ou `./build.sh epix2`) → `bin/ArcSolaire.prg` (la clé de signature est créée au premier lancement, hors Git).
3. Simulateur : `"$(cat ~/Library/Application\ Support/Garmin/ConnectIQ/current-sdk.cfg)/bin/connectiq"` puis `monkeydo bin/ArcSolaire.prg epix2pro47mm`.

## Installer sur la montre

Brancher la montre en USB. Sur Mac, elle parle MTP : passer par [OpenMTP](https://openmtp.ganeshrvel.com). Copier `bin/ArcSolaire.prg` dans `GARMIN/APPS/`, débrancher, puis choisir « Arc solaire » dans les cadrans.

## Réglages

Couleur d'accent (ambre, glacier, corail, blanc) depuis Garmin Connect, uniquement si le cadran passe par le Store ; en sideload, l'accent reste ambre (propriété `Accent` dans `resources/settings/properties.xml`).

## Jour et nuit

L'arc du haut porte deux courses :

- **Jour** (lever ≤ maintenant ≤ coucher) : le soleil ambre avance du lever (à gauche, ▲) au coucher (à droite, ▼), l'arc se remplit en ambre.
- **Nuit** : la lune avance du dernier coucher (à gauche, ▼) au prochain lever (à droite, ▲), l'arc se remplit d'un bleu froid. Avant minuit : coucher d'aujourd'hui → lever de demain ; après minuit : coucher d'hier → lever d'aujourd'hui. Fraction = (maintenant − début) / (fin − début).
- Toujours allumé : anneau ambre le jour, croissant en contour la nuit.
- Les heures sont calculées quand la course en cours se termine (au lever, au coucher), pas à chaque mise à jour. Sans position connue : « --:-- » et arc vide.

## Données

| Zone | Source |
|---|---|
| Lever, coucher (course du jour ou de la nuit) | `Weather.getSunrise/getSunset` (API 3.3) sur la veille, le jour et le lendemain, position : GPS d'activité, sinon station météo, sinon dernière position gardée |
| FC (ligne entre l'arc et la date) | `Activity.getActivityInfo().currentHeartRate`, sinon dernier échantillon de l'historique |
| Étages (métrique de gauche) | `ActivityMonitor.getInfo().floorsClimbed` ; « -- » si absent |
| Pas (métrique du centre) | `ActivityMonitor.getInfo().steps` et `stepGoal` |
| Récupération (métrique de droite) | `ActivityMonitor.Info.timeToRecovery` (heures) ; « -- » si la montre ne l'expose pas |
| Batterie | `System.getSystemStats().battery` |

## À vérifier au premier essai

- Pas encore compilé : le SDK n'est pas installé sur la machine où il a été écrit.
- Polices vectorielles (`RobotoCondensedBold`) : repli automatique sur les polices intégrées si la montre ne les a pas.
- Temps de récupération exposé ou non par le firmware.

## v3 « Spirale orange » (17/12/2026)

Décor en papier roulé, d'après les fonds d'écran de Renaud. Rendus validés : `design/reference-jour.png`, `design/reference-nuit.png` (toutes les étapes : https://claude.ai/artifact/Ek9tR9teZ3dJCMSJU9K2fs).

Illustrations générées par ChatGPT (`image_gen` de Codex) sur Minimus, en haute définition, à réduire à l'écran de 416 px :

- `design/assets/fond-jour.png`, `fond-nuit.png` : fond carré complet (ciel en spirale en haut, centre noir pur, collines en bas), sans texte ni soleil.
- `design/assets/soleil.png`, `lune.png` : soleil en papier roulé et croissant de lune, PNG transparents, posés sur l'arc par le code.
