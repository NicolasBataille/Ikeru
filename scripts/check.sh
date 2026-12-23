#!/usr/bin/env bash
# Every check that can run without a Mac: used by CI (check workflow), the
# Stop hook and by hand. Works from a fresh clone on Ubuntu or macOS.
# Swift is only compiled and tested on macOS (SwiftData, AVFoundation and
# Vision do not exist on Linux); on Linux the macOS CI job covers it.
set -euo pipefail
cd "$(dirname "$0")/.."

step() { printf '\n== %s\n' "$*"; }

step "i18n lint"
python3 -W ignore scripts/i18n-lint.py --baseline scripts/i18n-lint-baseline.json

step "YAML syntax (workflows, project.yml)"
yaml_files=(.github/workflows/*.yml project.yml)
if python3 -c 'import yaml' 2>/dev/null; then
  python3 - "${yaml_files[@]}" <<'PY'
import sys, yaml
for path in sys.argv[1:]:
    with open(path) as f:
        yaml.safe_load(f)
    print("ok", path)
PY
elif command -v ruby >/dev/null 2>&1; then
  for f in "${yaml_files[@]}"; do
    ruby -ryaml -e 'YAML.load_file(ARGV[0]); puts "ok #{ARGV[0]}"' "$f"
  done
else
  echo "ERROR: neither PyYAML nor ruby is available to validate YAML" >&2
  exit 1
fi

step "Supabase edge functions (deno check)"
if command -v deno >/dev/null 2>&1; then
  for f in supabase/functions/*/index.ts; do
    deno check "$f"
  done
else
  echo "deno not installed: edge functions NOT type-checked here (skipped)"
fi

step "IkeruCore tests (Swift)"
if [ "$(uname -s)" = "Darwin" ]; then
  (cd IkeruCore && swift test --no-parallel)
else
  echo "Not verifiable on Linux (SwiftData/AVFoundation/Vision): left to the macOS CI job of the PR"
fi

# Acceptance tests of the task in progress, if any (shell or python scripts).
if [ -d tests/acceptance ] && compgen -G "tests/acceptance/*" >/dev/null; then
  step "acceptance tests"
  for t in tests/acceptance/*.sh; do [ -e "$t" ] && bash "$t"; done
  for t in tests/acceptance/*.py; do [ -e "$t" ] && python3 "$t"; done
fi

step "all checks passed"
