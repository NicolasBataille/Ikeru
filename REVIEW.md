# Relecture des PR

Ici, un échec, c'est : une modif qui touche aux workflows de déploiement (`ci.yml`, `supabase-deploy-function.yml`), à la suppression de compte (`supabase/functions/delete-account`), aux migrations Supabase ou à `docs/privacy.html` ; un secret, un chemin de machine ou une info personnelle dans un dépôt public ; une PR qui vise `master` au lieu de `dev` ; un nouveau fichier Swift non inscrit dans `Ikeru.xcodeproj` ; un texte visible sans traduction française ; du contenu au-delà de JLPT N5.

- Chaque remarque cite un fichier et une ligne. Sans preuve, pas de remarque.
- Ne refais pas ce que la CI vérifie déjà (`scripts/check.sh` : i18n, YAML, fonction Supabase ; les jobs macOS de `ci.yml` : SwiftLint, compilation, tests).
- Une PR qui modifie `scripts/check.sh`, `tests/acceptance/`, `.claude/` ou `.github/` le signale en premier.
- Au plus cinq remarques de style.
- Écris le résumé en français, pour quelqu'un qui ne lit pas le code : ce qui change pour l'utilisateur de l'app, et si c'est sûr à fusionner.
