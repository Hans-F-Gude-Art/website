#!/bin/bash
# Pre-commit hook: validates gallery data files against artwork collection and
# lints the Python scripts when any of them are staged.
# This script is version-controlled in _scripts/ and symlinked to .git/hooks/pre-commit

set -e

echo "Validating gallery data..."
python3 _scripts/validate_galleries.py

echo "Gallery validation passed."

if git diff --cached --name-only --diff-filter=ACM | grep -q '\.py$'; then
  make lint-scripts
fi
