{ lib
, stdenvNoCC
, fetchFromGitHub
, jq
}:

stdenvNoCC.mkDerivation {
  pname = "framework-dsp";
  version = "0-unstable-2025-01-18";

  src = fetchFromGitHub {
    owner = "cab404";
    repo = "framework-dsp";
    rev = "6e5b8e7a5d1f422bcaa2f237f28223fe2292ca38";
    hash = "sha256-nqAFmeDfEOMwZArs4AKo2ANzcOVEkEV4dqLqKYlu5tk=";
  };

  nativeBuildInputs = [ jq ];
  dontBuild = true;

  # Rewrite deprecated EasyEffects kernel-path entries to kernel-name for EasyEffects 8.x.
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/share/easyeffects/irs" "$out/share/easyeffects/output"
    cp config/irs/*.irs "$out/share/easyeffects/irs/"
    for preset in config/output/*.json; do
      jq 'walk(
        if type == "object" and has("kernel-path") then
          .["kernel-name"] = (.["kernel-path"] | split("/") | last | sub("\\.irs$"; ""))
          | del(.["kernel-path"])
        else
          .
        end
      )' "$preset" > "$out/share/easyeffects/output/$(basename "$preset")"
    done
    runHook postInstall
  '';

  meta = with lib; {
    description = "EasyEffects DSP presets and impulse responses for Framework Laptops";
    homepage = "https://github.com/cab404/framework-dsp";
    license = licenses.wtfpl;
    platforms = platforms.linux;
  };
}
