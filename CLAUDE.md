# Règles pour Claude Code dans ce dépôt

## Le projet en une phrase

Ikeru : app iOS pour apprendre le japonais (Swift 6, SwiftUI, SwiftData), avec une montre, un widget et un backend Supabase. Vue d'ensemble : `README.md`.

## Façon de travailler

- Ouvre toujours ta PR vers `dev`, jamais vers `master`. Ne pousse jamais sur `master` : chaque push dessus envoie un build TestFlight, déploie la fonction Supabase et publie la page de confidentialité. Ne fusionne rien : Nikou décide.
- Le dépôt est public : aucun secret, aucun chemin de machine, aucune adresse ni information personnelle dans un fichier, un commit ou une PR.
- Nikou ne lit pas le code : décris tes changements en phrases (ce qui change pour l'utilisateur de l'app, ce que ça protège), sans diff.
- Messages de commit : `<type>: <description>` en anglais (`feat`, `fix`, `docs`, `chore`, `test`).
- Tests : `bash scripts/check.sh`. Fini veut dire : ce script passe et la PR est ouverte. Ne modifie ni ce script ni `tests/acceptance/` pour faire passer un test : ce sont eux qui disent si c'est fini.
- Pour voir l'app tourner pour de vrai (sur Mac seulement) : skill `verify` (`.claude/skills/verify/SKILL.md`).

## Ce que le cloud ne peut pas faire

- Swift ne compile pas sous Linux (SwiftData, AVFoundation, Vision). Dans une session cloud, `scripts/check.sh` ne vérifie donc que l'i18n, les fichiers YAML et la fonction Supabase. Le Swift n'est vérifié que par la CI macOS de la PR : attends-la avec `gh pr checks` avant de dire que c'est fini, et lis ses échecs.
- Hors limites : déployer (`supabase functions deploy`, `supabase db push`, TestFlight, fastlane), toucher à `ci.yml` et à `supabase-deploy-function.yml`.

## Pièges connus

- `Ikeru.xcodeproj` est versionné et c'est lui que la CI compile (elle ne lance pas xcodegen). Un nouveau fichier Swift doit y être inscrit avec `ruby scripts/add-to-xcodeproj.rb <chemin> <cible>`, sinon il n'est pas compilé. Ne modifie pas le `.pbxproj` à la main. Si tu changes la structure des cibles, mets aussi `project.yml` à jour.
- Les tests de `IkeruCore` se lancent avec `swift test --no-parallel` (les suites SwiftData se marchent dessus sinon). `LegacyStoreMigrationTests` doit tourner seul dans son processus : `swift test --no-parallel --filter LegacyStoreMigration`.
- Tout texte visible doit exister en français dans `Localizable.xcstrings` : `scripts/i18n-lint.py` bloque les nouvelles fuites (la dette existante est dans `scripts/i18n-lint-baseline.json`, ne l'agrandis pas).
- La suppression de compte (`supabase/functions/delete-account`), les migrations Supabase et `docs/privacy.html` ont des effets légaux ou irréversibles : ne les modifie que si la tâche le demande explicitement, et dis-le en tête de la PR.
- Le périmètre du contenu est JLPT N5, volontairement : n'ajoute pas de contenu N4 ou plus.
