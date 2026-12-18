---
name: verify
description: Build and run the Ikeru app in the iOS simulator and look at the screens. Use after a change to views, flows, localisation or the project file, before saying it works. Mac only.
---

# Voir l'app tourner pour de vrai

`scripts/check.sh` prouve que les tests de `IkeruCore` passent ; ce skill prouve que l'app construite démarre et que l'écran touché est bon. Il ne marche que sur un Mac avec Xcode : dans une session cloud, lance `bash scripts/check.sh`, ouvre la PR et attends la CI macOS (`gh pr checks`).

1. `bash scripts/check.sh` (i18n, YAML, fonction Supabase, tests Swift).
2. Si tu as ajouté ou déplacé des cibles : `xcodegen generate`, puis relis `git diff --stat Ikeru.xcodeproj` (le projet versionné est celui que la CI compile).
3. Compile pour le simulateur : `xcodebuild build -project Ikeru.xcodeproj -scheme Ikeru -destination 'platform=iOS Simulator,name=iPhone 16' -skipPackagePluginValidation CODE_SIGNING_ALLOWED=NO`. Une erreur de compilation est un échec, pas un avertissement.
4. Utilise le skill `ios-simulator-skill` pour lancer l'app construite, parcourir l'écran touché (et l'accueil) et prendre des captures. Regarde-les vraiment : texte coupé, français manquant, écran vide, plantage au lancement.
5. Pour un texte visible, vérifie les deux langues (réglages du simulateur : français et anglais).
6. Dis en phrases ce que tu as vu, et quelles captures tu as regardées.

Le backend Supabase (sync, suppression de compte) n'est pas testable depuis le simulateur sans clés : ne déploie rien et ne lance aucune commande `supabase` qui écrit.
