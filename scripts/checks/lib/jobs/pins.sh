#!/usr/bin/env bash
# Job pins: the settings lists agree (docs/SETTINGS.md, .env.example, docker-compose.yml), and on a release tag both
# images are pinned by digest and the module's version is the tag. The checks are in pins.py beside this script.
# Run from the repository root: bash scripts/checks/lib/jobs/pins.sh. Exit 0 when every check passes.

set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../../../.."
exec python3 -I scripts/checks/lib/jobs/pins.py
