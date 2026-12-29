#!/usr/bin/env bash
# Clear stale Btrfs free-space trees on unmounted partitions so Calamares can shrink them.
set -euo pipefail

while IFS= read -r device; do
  [[ -n "${device}" ]] || continue
  if findmnt --source "${device}" >/dev/null 2>&1; then
    echo "INFO: ${device} is mounted; skipping."
    continue
  fi

  if check_output="$(btrfs check "${device}" 2>&1)"; then
    echo "INFO: ${device} passed btrfs check."
    continue
  fi

  if ! grep -q "has no corresponding block group" <<< "${check_output}"; then
    echo "WARNING: ${device} failed btrfs check with an error that cannot be auto-repaired."
    echo "${check_output}"
    continue
  fi

  echo "INFO: Clearing stale free-space tree on ${device}..."
  if btrfs rescue clear-space-cache v2 "${device}"; then
    if btrfs check "${device}" >/dev/null 2>&1; then
      echo "INFO: ${device} now passes btrfs check."
    else
      echo "WARNING: ${device} still fails btrfs check."
    fi
  else
    echo "WARNING: Failed to clear free-space tree on ${device}."
  fi
done < <(lsblk --noheadings --list --paths --output NAME,FSTYPE | awk '$2 == "btrfs" { print $1 }')

exit 0
