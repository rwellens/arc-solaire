# Arc solaire

<p align="center"><img src="docs/banniere.jpg" alt="Arc solaire au poignet, face aux volcans du Cantal au coucher du soleil"></p>

Cadran Connect IQ perso pour la Garmin epix Pro (Gen 2) 47 mm (compile aussi pour l'Epix 2), version v3 « Spirale orange » : décor en papier roulé (ciel en spirale, collines), course du soleil ou de la lune sur un arc fin, date, heure en grand, trois colonnes (étages, pas, récupération), fréquence cardiaque avec la courbe du jour, un point par heure pour les pas, batterie. Mode toujours allumé sobre (sans décor, léger décalage chaque minute contre le marquage).

<p align="center">
  <img src="docs/jour.jpg" width="340" alt="Arc solaire de jour : ciel en spirale orange, soleil sur l'arc">
  <img src="docs/nuit.jpg" width="340" alt="Arc solaire de nuit : ciel indigo, lune sur l'arc">
</p>
<p align="center"><em>Rendus de conception : le jour (à gauche) et après le coucher du soleil (à droite).</em></p>

<p align="center">
  <img src="docs/fond-jour.jpg" width="200" alt="Décor de jour : spirale orange et collines">
  <img src="docs/soleil.png" width="110" alt="Soleil en papier roulé">
  <img src="docs/lune.png" width="110" alt="Croissant de lune en papier">
  <img src="docs/fond-nuit.jpg" width="200" alt="Décor de nuit : spirale indigo et collines">
</p>
<p align="center"><em>Les illustrations en papier roulé : décor de jour, soleil, lune, décor de nuit.</em></p>

## Construire

1. Installer Java (`brew install --cask temurin`) et le [SDK Manager Connect IQ](https://developer.garmin.com/connect-iq/sdk/), se connecter avec le compte Garmin, télécharger le dernier SDK et l'appareil **epix Pro (Gen 2) 47 mm** (`epix2pro47mm`, API 5.2).
2. `./build.sh` (ou `./build.sh epix2`) → `bin/ArcSolaire.prg` (la clé de signature est créée au premier lancement, hors Git).
3. Simulateur : `"$(cat ~/Library/Application\ Support/Garmin/ConnectIQ/current-sdk.cfg)/bin/connectiq"` puis `monkeydo bin/ArcSolaire.prg epix2pro47mm`.

## Installer sur la montre

Brancher la montre en USB. Sur Mac, elle parle MTP : passer par [OpenMTP](https://openmtp.ganeshrvel.com) ou libmtp (`brew install libmtp`). Copier `bin/ArcSolaire.prg` dans `GARMIN/APPS/`, débrancher, puis choisir « Arc solaire » dans les cadrans. La montre peut se présenter d'abord en mode Garmin (produit USB `0x0003`) avant de basculer en MTP : attendre quelques dizaines de secondes.

## Jour et nuit

L'arc du haut (trait fin or pâle, petits chevrons aux deux bouts) porte deux courses :

- **Jour** (lever ≤ maintenant ≤ coucher) : fond `fond_jour` (spirale orange), le soleil en papier avance du lever (à gauche) au coucher (à droite). Jour de la semaine, icônes et courbe de FC en ambre, cœur rouge.
- **Nuit** : fond `fond_nuit` (spirale bleue), la lune avance du dernier coucher (à gauche) au prochain lever (à droite). Avant minuit : coucher d'aujourd'hui → lever de demain ; après minuit : coucher d'hier → lever d'aujourd'hui. Jour de la semaine, icônes, cœur et courbe en or pâle.
- Fraction = (maintenant − début) / (fin − début). Les heures sont recalculées quand la course en cours se termine (au lever, au coucher) et toutes les 30 minutes, pour suivre un trajet. Sans position connue : « --:-- », ni soleil ni lune.
- Le fond est un seul bitmap 416 × 416 chargé à la bascule jour/nuit (l'autre est libéré) ; le ciel est dessiné 24 unités plus haut que les collines pour laisser les heures et la date sur le noir. En simulateur, le cadran utilise environ 19 ko sur 124 ko.
- Toujours allumé : pas de fond, ni courbe, ni points ; arc gris très discret, soleil en cercle ambre ou lune en contour, date et heure fine, décalage de quelques pixels chaque minute.

## Données

| Zone | Source |
|---|---|
| Heures aux bouts de l'arc (lever et coucher, ou coucher puis prochain lever) | `Weather.getSunrise/getSunset` (API 3.3) sur la veille, le jour et le lendemain ; position : météo de moins de trois heures, sinon GPS d'activité s'il a bougé, sinon dernière position gardée |
| Étages (colonne de gauche) | `ActivityMonitor.getInfo().floorsClimbed` ; « -- » si absent |
| Pas (colonne du centre) | `ActivityMonitor.getInfo().steps` (nombre seul, sans barre ni objectif) |
| Récupération (colonne de droite) | `ActivityMonitor.Info.timeToRecovery` (heures) ; « -- » si la montre ne l'expose pas |
| FC en grand | `Activity.getActivityInfo().currentHeartRate`, sinon dernier échantillon de l'historique |
| Courbe de FC | `ActivityMonitor.getHeartRateHistory` depuis minuit, moyennée en 72 points sur la largeur, recalculée au plus une fois par minute ; repère vertical sur l'heure actuelle |
| Points des pas (un par heure) | pas de l'heure = total du jour − heures précédentes, gardés dans `Storage` (clé `stepHours` : date puis 24 entrées), remis à zéro à minuit ; plus clair au-delà de 300 puis 1 000 pas, heures à venir presque éteintes |
| Batterie | `System.getSystemStats().battery`, icône crème remplie d'orange (or pâle la nuit, rouge sous 15 %) |

## À vérifier au premier essai

- Polices vectorielles (`BionicBold` pour l'heure, `RobotoCondensedBold` ailleurs) : repli automatique sur les polices intégrées si la montre ne les a pas.
- Courbe de FC et points des pas avec de vraies données (le simulateur donne une FC plate et 0 pas).
- Temps de récupération exposé ou non par le firmware.

## v3 « Spirale orange » (17/12/2026)

Décor en papier roulé (quilling). Rendus validés : `design/reference-jour.png`, `design/reference-nuit.png`.

Illustrations générées par ChatGPT (`image_gen` de Codex), en haute définition, à réduire à l'écran de 416 px :

- `design/assets/fond-jour.png`, `fond-nuit.png` : fond carré complet (ciel en spirale en haut, centre noir pur, collines en bas), sans texte ni soleil.
- `design/assets/soleil.png`, `lune.png` : soleil en papier roulé et croissant de lune, PNG transparents, posés sur l'arc par le code.

Versions écran dans `resources/drawables` : `fond_jour.png`, `fond_nuit.png` (416 × 416, `sips -z`), `sun.png` (30 × 30) et `moon.png` (29 × 30), recadrés sur le motif, débarrassés des éclats de détourage et réduits à 30 px.

## Auteurs et licence

- Code : écrit avec Claude (Claude Code d'Anthropic), relu et testé sur la montre.
- Illustrations (`design/assets`, et leurs versions réduites dans `resources/drawables`) : générées avec ChatGPT.
- Licence MIT (voir `LICENSE`), pour le code comme pour les illustrations.

Garmin, epix et Connect IQ sont des marques de Garmin Ltd. Ce projet perso n'est ni affilié à Garmin, ni soutenu par Garmin.
