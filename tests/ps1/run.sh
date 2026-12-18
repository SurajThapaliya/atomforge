#!/usr/bin/env bash
# Runs bootstrap.ps1 scenario tests under PowerShell 7 (Linux container, native arch).
# Needs Docker. First run builds a local image `af-pwsh:local` (downloads Ubuntu 22.04 +
# the official PowerShell 7.4.6 release for the host architecture).
# Does NOT cover Windows PowerShell 5.1 — run bootstrap.ps1 on a Windows machine for that.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FW="$(cd "$HERE/../.." && pwd)"
if ! docker image inspect af-pwsh:local >/dev/null 2>&1; then
  ARCH="$(uname -m)"; case "$ARCH" in arm64|aarch64) PA=arm64 ;; *) PA=x64 ;; esac
  docker run --name af-pwsh-build -e PWSH_ARCH="$PA" -v "$HERE:/s:ro" ubuntu:22.04 bash /s/setup-pwsh.sh
  docker commit af-pwsh-build af-pwsh:local >/dev/null; docker rm af-pwsh-build >/dev/null
fi
docker run --rm -v "$FW:/fw:ro" -v "$HERE/in_container.sh:/in_container.sh:ro" af-pwsh:local bash /in_container.sh
