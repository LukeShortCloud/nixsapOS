#!/usr/bin/env bash
# Test upgrading a host flake from a previous release tag (default: latest tag) to the current repo commit.
set -euo pipefail

repo_dir="$(pwd)"
from_tag="${1:-$(git tag --sort=-v:refname | head -n 1)}"
if [[ -z "${from_tag}" ]]; then
  echo "No release tag found to test upgrades from." >&2
  exit 1
fi

test_dir="$(mktemp -d)"
trap 'rm -rf "${test_dir}"' EXIT

echo "Testing upgrade from ${from_tag} to HEAD..."
test_profile() {
  local name="$1"
  local expected_variant="$2"
  local expected_secure="$3"
  local profile_dir="${test_dir}/${name}"
  local cfg_text

  mkdir -p "${profile_dir}"
  git show "${from_tag}:templates/host/flake.nix" > "${profile_dir}/flake.nix"
  cfg_text="$(git show "${from_tag}:templates/host/configuration.nix")"
  local p_free='# nixsapos.productivity.selection = "free";'
  local p_free_on='nixsapos.productivity.selection = "free";'
  local p_unfree_on='nixsapos.productivity.selection = "unfree";'
  local g_unfree='# nixsapos.gaming.selection = "unfree";'
  local g_free_on='nixsapos.gaming.selection = "free";'
  local g_unfree_on='nixsapos.gaming.selection = "unfree";'
  local snapper='# nixsapos.image.snapper.enable = true;'
  local snapper_on='nixsapos.image.snapper.enable = true;'
  case "${name}" in
    minimal) ;;
    secure)
      cfg_text="${cfg_text/encryption.enable = false;/encryption.enable = true;}"
      ;;
    free)
      cfg_text="${cfg_text/"${p_free}"/"${p_free_on}"}"
      cfg_text="${cfg_text/"${g_unfree}"/"${g_free_on}"}"
      ;;
    unfree-snapper)
      cfg_text="${cfg_text/"${p_free}"/"${p_unfree_on}"}"
      cfg_text="${cfg_text/"${g_unfree}"/"${g_unfree_on}"}"
      cfg_text="${cfg_text/"${snapper}"/"${snapper_on}"}"
      ;;
  esac
  printf '%s\n' "${cfg_text}" > "${profile_dir}/configuration.nix"

  nix --extra-experimental-features "nix-command flakes" flake lock \
    --override-input nixsapos "git+file://${repo_dir}?ref=refs/tags/${from_tag}" \
    "path:${profile_dir}" >/dev/null
  nix --extra-experimental-features "nix-command flakes" flake lock \
    --override-input nixsapos "git+file://${repo_dir}" \
    "path:${profile_dir}" >/dev/null

  local expected_pwless="true"
  [[ "${expected_secure}" == "true" ]] && expected_pwless="false"
  nix --extra-experimental-features "nix-command flakes" eval --impure --raw --expr "
    let
      nixsapos = (builtins.getFlake \"${profile_dir}\").inputs.nixsapos;
      cfg = (nixsapos.inputs.nixpkgs.lib.nixosSystem {
        system = \"x86_64-linux\";
        modules = [
          nixsapos.nixosModules.default
          nixsapos.nixosModules.image
          ${profile_dir}/configuration.nix
        ];
      }).config;
      check = cond: msg: if cond then \"\" else throw \"${name}: \${msg}\";
      err =
        check (cfg.system.nixos.variant_id == \"${expected_variant}\")
          \"expected variant_id=${expected_variant}, got \${cfg.system.nixos.variant_id}\"
        + check (cfg.nixsapos.plasma.passwordlessLogin == ${expected_pwless})
          \"unexpected passwordlessLogin\"
        + check (cfg.services.firewalld.enable == ${expected_secure})
          \"unexpected firewalld.enable\"
        + check (cfg.security.apparmor.enable == ${expected_secure})
          \"unexpected apparmor.enable\"
        + check (cfg.security.sudo.wheelNeedsPassword == ${expected_secure})
          \"unexpected wheelNeedsPassword\";
    in
    err + builtins.unsafeDiscardStringContext cfg.system.build.toplevel.drvPath
  "
  echo ""
  echo "  PASS: ${name} (${from_tag} -> HEAD, variant=${expected_variant})"
}

test_profile "minimal" "minimal" "false"
test_profile "secure" "secure" "true"
test_profile "free" "minimal" "false"
test_profile "unfree-snapper" "performance" "false"
echo "All upgrade checks passed."
