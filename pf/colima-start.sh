#!/usr/bin/env bash
# Usage: colima-start.sh [--oracle]
set -euo pipefail

PROFILE=default
ORACLE=false
[[ "${1:-}" == "--oracle" ]] && { ORACLE=true; PROFILE=oracle; }

CA_FILE="$HOME/corp-ca.pem"
[[ -f "$CA_FILE" ]] || security find-certificate -a -p /Library/Keychains/System.keychain > "$CA_FILE"

# only one VM at a time
OTHER=$([[ $ORACLE == true ]] && echo default || echo oracle)
colima stop --profile "$OTHER" 2>/dev/null || true

if [[ $ORACLE == true ]]; then
  colima start --profile oracle --arch x86_64 --vm-type qemu --cpu 4 --memory 8 --disk 60
  CONTEXT=colima-oracle
else
  colima start --arch aarch64 --vm-type vz --vz-rosetta --cpu 4 --memory 8 --disk 60 --dns 172.31.58.13
  CONTEXT=colima
fi

# import corporate CA (lost whenever the VM is recreated)
colima ssh --profile "$PROFILE" -- sudo mkdir -p /usr/local/share/ca-certificates
colima ssh --profile "$PROFILE" -- sudo tee /usr/local/share/ca-certificates/corp-ca.crt < "$CA_FILE" > /dev/null
colima ssh --profile "$PROFILE" -- sudo update-ca-certificates
colima ssh --profile "$PROFILE" -- sudo systemctl restart docker

docker context use "$CONTEXT"
docker info --format 'Docker up, arch: {{.Architecture}}'
