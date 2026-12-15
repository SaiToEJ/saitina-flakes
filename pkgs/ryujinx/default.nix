# Paquete "ryujinx": launcher estable de Ryujinx (Ryubing), el emulador de
# Nintendo Switch que publica ryujinx.app, como AppImage mutable.
#
# Mismo criterio que pkgs/lichii (ver «Política obligatoria de versiones»
# en AGENTS.md): nixpkgs trae `ryubing`, pero a 1.3.3, y esa versión no
# implementa los comandos Prepo 10106/10107 que los juegos con SDK nuevo
# (p. ej. BOTW 1.9.0 con firmware 21.0.0+) llaman al guardar el reporte
# de juego: la partida muere con NotImplementedException a los ~2 min.
# La 1.4.0 de ryujinx.app sí los implementa. Por tanto, launcher mutable:
# Nix instala el comando, el AppImage se descarga a
# ~/.local/share/ryujinx-appimage/ solo si falta, y NUNCA se actualiza en
# un rebuild ni en un arranque. Refrescarlo es una orden explícita:
# `ryujinx --update`.
#
# La URL no contiene versión: se resuelve en cada descarga desde la API
# oficial (`latest/query`), que devuelve el tag y la URL del asset de la
# última release estable. La configuración, las keys, el firmware y los
# guardados viven en ~/.config/Ryujinx y no se tocan: esta 1.4.0 comparte
# el mismo directorio que la 1.3.3 de nixpkgs.
#
# El AppImage no corre tal cual en NixOS (runtime FHS ausente), por eso
# se lanza con `appimage-run` de nixpkgs, igual que Lichii.
{ lib, writeShellApplication, appimage-run, curl, symlinkJoin }:

let
  queryUrl =
    "https://update.ryujinx.app/latest/query?os=linuxai&arch=amd64&rc=stable";

  launcher = writeShellApplication {
    name = "ryujinx";
    runtimeInputs = [ appimage-run curl ];
    text = ''
      # Directorio propio del launcher, SEPARADO de los datos del emulador
      # (~/.config/Ryujinx): mezclar aquí el AppImage con config, keys,
      # firmware y guardados haría que un "borrar datos" se llevara la
      # imagen por delante (mismo criterio que lichii-appimage).
      data_dir="''${XDG_DATA_HOME:-$HOME/.local/share}/ryujinx-appimage"
      app="$data_dir/ryujinx.AppImage"
      query_url="${queryUrl}"

      # `--update` solo como primer argumento: es nuestro flag, no del
      # emulador. Fuerza la descarga sin tocar nada más.
      force=0
      if [ "''${1:-}" = "--update" ]; then
        force=1
        shift
      fi

      if [ "$force" -eq 1 ] || [ ! -x "$app" ]; then
        mkdir -p "$data_dir"
        meta="$(curl -fsSL "$query_url")"
        url="$(printf '%s' "$meta" | sed -n 's/.*"download_url"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')"
        tag="$(printf '%s' "$meta" | sed -n 's/.*"tag"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')"
        if [ -z "$url" ]; then
          echo "ryujinx: no se pudo resolver la descarga desde $query_url" >&2
          exit 1
        fi
        tmp="$app.tmp.$$"
        trap 'rm -f "$tmp"' EXIT
        echo "ryujinx: descargando la última release (${tag:-desconocida})..." >&2
        curl -fL --retry 3 --retry-delay 2 -o "$tmp" "$url"
        chmod 0755 "$tmp"
        mv -f "$tmp" "$app"
        trap - EXIT
        printf '%s\n' "''${tag:-desconocida}" > "$data_dir/release"
        echo "ryujinx: descarga completada" >&2
      fi

      # El actualizador interno del AppImage puede guardar la versión
      # anterior como "$app.prev" y no refrescar nuestra nota de versión.
      # Si hay un .prev, hubo una actualización desde la propia app:
      # retiramos el respaldo e invalidamos la nota para volver a
      # consultar el tag. No conservamos versiones previas.
      prev_found=0
      for prev in "$data_dir"/*.prev; do
        [ -e "$prev" ] || continue
        prev_found=1
        rm -f -- "$prev"
      done
      if [ "$prev_found" -eq 1 ]; then
        rm -f "$data_dir/release"
      fi

      # Qué release está instalada, desde la misma API oficial (una
      # petición, sin token y sin fijar versión en el repo).
      if [ ! -f "$data_dir/release" ]; then
        meta="$(curl -fsSL "$query_url" || true)"
        tag="$(printf '%s' "$meta" | sed -n 's/.*"tag"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')"
        printf '%s\n' "''${tag:-desconocida}" > "$data_dir/release"
        echo "ryujinx: instalado (${tag:-desconocida})" >&2
      fi

      # El runtime .NET del AppImage aborta al arrancar si no encuentra
      # ICU dentro del FHS de appimage-run en NixOS (exit 134 antes de
      # loguear nada). El modo invariant lo evita; el precio es cultura
      # fija en la UI, sin efecto en los juegos emulados.
      export DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1
      # appimage-run hace chdir al $PWD en el sandbox, pero monta un
      # /etc temporal: con cwd bajo /etc (p. ej. ~/.nixos -> /etc/nixos)
      # bwrap no lo resuelve y aborta antes de arrancar. En ese único
      # caso se entra desde $HOME; en el resto se conserva el cwd (los
      # argumentos con rutas relativas siguen funcionando).
      case "$(pwd -P)" in
        /etc|/etc/*) cd "$HOME" || true ;;
      esac
      exec appimage-run "$app" "$@"
    '';
  };
in
symlinkJoin {
  name = "ryujinx";
  paths = [ launcher ];

  # El AppImage trae su propio .desktop, pero vive dentro de la imagen y
  # solo sería visible tras extraerla. Este entra al catálogo del sistema
  # para que aparezca en loon-launch (Super+Space) y en el buscador.
  postBuild = ''
    mkdir -p "$out/share/applications"
    cat > "$out/share/applications/ryujinx.desktop" <<EOF
    [Desktop Entry]
    Type=Application
    Name=Ryujinx
    GenericName=Nintendo Switch emulator
    Comment=Run Nintendo Switch games
    Exec=$out/bin/ryujinx %U
    Icon=joystick
    Terminal=false
    Categories=Game;Emulator;
    EOF
  '';

  meta = {
    description = "Emulador de Nintendo Switch (Ryujinx) como launcher mutable desde ryujinx.app";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
  };
}
