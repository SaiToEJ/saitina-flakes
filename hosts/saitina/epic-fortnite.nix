# Runtime GE-Proton reproducible para el launcher oficial de Epic (Flatpak)
# en saitina. Unidad T1 del spec odd/tasks/saitina-epic-fortnite.md (S2, S3):
# la derivación geRuntime compone el árbol del runtime a partir de
# pkgs.proton-ge-bin.steamcompattool (sin versión fijada a mano):
#   - cada entrada del store de GE queda como enlace simbólico, salvo
#     `proton` y `protonfixes`;
#   - `proton.epic` enlaza al `proton` original de GE;
#   - `proton` es el router (abajo), archivo real ejecutable;
#   - `protonfixes/` es un directorio real con enlaces a cada archivo de
#     `protonfixes` de GE, incluido umu-database.csv (ya viene en el árbol
#     de GE-Proton11-1, 92383 bytes, así que no se copia al repo).
# El servicio que arma compat/runtime/GE-Proton10-34 en el launcher es T2.
{ lib, pkgs, ... }:

let
  ge = pkgs.proton-ge-bin.steamcompattool;

  # Router del launcher de Epic (adaptado del router manual que vivía en
  # ~/.var/app/com.epicgames.launcher/.../GE-Proton10-34/proton): sin logging
  # (termina en exec "$epic_proton" "$@"), mantiene el cd al directorio de
  # Proton, el default de PROTON_EAC_RUNTIME y busca umu-database.csv en
  # $stub_dir/protonfixes/.
  protonRouter = pkgs.writeText "proton-epic-router" ''
    #!/bin/sh
    # Router Proton para el launcher oficial de Epic (idea de Adiker/egl-arch).
    # Epic lanza Proton pelado, sin UMU_ID ni STORE, asi que protonfixes nunca
    # aplica los arreglos del juego. Este router suple UMU_ID (desde
    # umu-database.csv, por nombre de prefijo) y STORE=egs, y delega al
    # proton original de GE (proton.epic).
    set -u
    stub_dir=$(dirname "$0")
    # El cwd heredado puede no existir (current_dir=/run/flatpak/doc/...):
    # protonfixes evalua os.getcwd() al importarse y falla. Entramos en la
    # carpeta de Proton.
    cd "$stub_dir" || exit 1
    : "''${PROTON_EAC_RUNTIME:=$HOME/.var/app/com.epicgames.launcher/data/eac_runtime}"
    export PROTON_EAC_RUNTIME
    epic_proton=$stub_dir/proton.epic
    app_name=$(basename "''${STEAM_COMPAT_DATA_PATH:-unknown}")
    if [ -z "''${UMU_ID:-}" ]; then
      csv=$stub_dir/protonfixes/umu-database.csv
      umu_id=$(awk -F, -v app="$app_name" '$2 == "egs" && $3 == app { print $4; exit }' "$csv" 2>/dev/null)
      UMU_ID=''${umu_id:-umu-default}
      STORE=''${STORE:-egs}
      export UMU_ID STORE
    fi
    # umu además expone el id numérico: protonfixes y el EAC lo usan
    case ''${UMU_ID:-} in
      umu-[0-9]*)
        num=''${UMU_ID#umu-}
        GAMEID=''${GAMEID:-$UMU_ID}
        STEAM_COMPAT_APP_ID=''${STEAM_COMPAT_APP_ID:-$num}
        SteamAppId=''${SteamAppId:-$num}
        SteamGameId=''${SteamGameId:-$num}
        export GAMEID STEAM_COMPAT_APP_ID SteamAppId SteamGameId
        ;;
    esac
    exec "$epic_proton" "$@"
  '';

  geRuntime = pkgs.runCommand "epic-fortnite-ge-runtime" { } ''
    mkdir -p "$out/protonfixes"
    for entry in ${ge}/*; do
      name="$(basename "$entry")"
      case "$name" in
        proton|protonfixes) continue ;;
      esac
      ln -s "$entry" "$out/$name"
    done
    ln -s "${ge}/proton" "$out/proton.epic"
    install -m755 ${protonRouter} "$out/proton"
    for entry in ${ge}/protonfixes/*; do
      ln -s "$entry" "$out/protonfixes/$(basename "$entry")"
    done
  '';
in
{
  options.epicFortnite.geRuntime = lib.mkOption {
    type = lib.types.package;
    readOnly = true;
    default = geRuntime;
    description = ''
      Runtime GE-Proton compuesto para el launcher de Epic (T1): enlaces a
      cada entrada de proton-ge-bin.steamcompattool salvo proton/protonfixes,
      proton.epic = proton original de GE, proton = router generado, y
      protonfixes/ real con enlaces al protonfixes de GE (incluye
      umu-database.csv).
    '';
  };
}
