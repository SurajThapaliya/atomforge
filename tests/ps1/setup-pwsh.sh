#!/usr/bin/env bash
# Container-side setup for tests/ps1/run.sh: installs PowerShell 7.4.6, python3 and git.
set -e
apt-get update -qq >/dev/null && apt-get install -y -qq curl ca-certificates libicu70 python3 git >/dev/null
curl -sSL -o /tmp/pwsh.tgz https://github.com/PowerShell/PowerShell/releases/download/v7.4.6/powershell-7.4.6-linux-${PWSH_ARCH:-arm64}.tar.gz
mkdir -p /opt/pwsh && tar -xzf /tmp/pwsh.tgz -C /opt/pwsh && chmod +x /opt/pwsh/pwsh && ln -s /opt/pwsh/pwsh /usr/local/bin/pwsh
pwsh -NoProfile -c '$PSVersionTable.PSVersion.ToString()'
