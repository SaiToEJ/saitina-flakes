# Paquete "vectorcraft": launcher estable de VectorCraft, editor de ilustración
# vectorial en Rust (MIT OR Apache-2.0, del equipo ArtCraft / storytold):
# reimplementación clean-room y open source de Adobe Illustrator.
#
# Mismo criterio que pkgs/filmcraft (del mismo equipo), pkgs/lichii y
# pkgs/open-video-downloader (ver allí el
# detalle de la política de versiones): no está en nixpkgs, y aunque publican AppImage, .deb,
# .rpm, flatpak, .pkg.tar.zst y tarball para Linux, ninguno de esos formatos se
# instala tal cual en NixOS. Por tanto launcher mutable: Nix instala el comando,
# el AppImage se descarga a ~/.local/share/vectorcraft-appimage/ solo si falta, y
# NUNCA se actualiza en un rebuild ni en un arranque. Refrescarlo es una orden
# explícita: `vectorcraft --update`.
#
# Diferencia con lichii: esos proyectos nombran su asset sin versión
# (p. ej. `lichii-linux-x86_64-pgo.AppImage`), así que
#   /releases/latest/download/<asset>
# resuelve sin fijar nada. Aquí los assets SÍ llevan el número
# (`vectorcraft-<ver>-linux-x86_64.AppImage`), así que una URL con nombre fijo
# obligaría a fijar la release en el repo, que es justo lo que prohíbe la
# política. La salida sin pin es resolver el asset en tiempo de descarga: la API
# pública de GitHub entrega el browser_download_url de la última release, y si
# esa ruta falla se cae al tag que devuelve el redirect de /releases/latest
# (mismo truco que usa lichii para anotar la versión instalada).
# En ningún caso el número de versión viaja dentro de este archivo.
#
# El AppImage no corre tal cual en NixOS (runtime FHS ausente → stub-ld), por
# eso se lanza con `appimage-run` de nixpkgs, que le aporta ese entorno.
{ lib, writeShellApplication, appimage-run, curl, jq, symlinkJoin }:

let
  latestApi = "https://api.github.com/repos/storytold/vectorcraft/releases/latest";
  releasesLatest = "https://github.com/storytold/vectorcraft/releases/latest";

  launcher = writeShellApplication {
    name = "vectorcraft";
    runtimeInputs = [ appimage-run curl jq ];
    text = ''
      # Directorio propio del launcher, SEPARADO de los proyectos del editor:
      # VectorCraft guarda sus .vectorcraft, autosaves y caché en otros sitios, pero
      # aun así la imagen se queda aquí para que un "borrar datos" de la app no
      # se lleve por delante el binario (mismo motivo que en lichii).
      data_dir="''${XDG_DATA_HOME:-$HOME/.local/share}/vectorcraft-appimage"
      app="$data_dir/vectorcraft.AppImage"

      # `--update` solo como primer argumento: es nuestro flag, no del editor.
      # Fuerza la descarga de la última release sin tocar nada más.
      force=0
      if [ "''${1:-}" = "--update" ]; then
        force=1
        shift
      fi

      # URL del AppImage de x86_64 de la última release, sin versión escrita en
      # el repo. La API va primero; el redirect va de respaldo por si la API
      # falla (rate limit sin token: 60 peticiones/hora por IP, y esto solo se
      # consulta al instalar o al actualizar, nunca en cada arranque).
      resolve_url() {
        url="$(curl -fsSL --retry 3 "${latestApi}" \
          | jq -r '[.assets[]? | .browser_download_url
                    | select(test("vectorcraft-[0-9.]+-linux-x86_64\\.AppImage$"))][0] // empty' \
          || true)"
        if [ -n "$url" ]; then
          printf '%s\n' "$url"
          return 0
        fi

        latest="$(curl -fsIL -o /dev/null -w '%{url_effective}' \
          "${releasesLatest}" || true)"
        tag="$(printf '%s' "$latest" | sed -n 's#.*/tag/\([^/]*\)$#\1#p')"
        if [ -z "$tag" ]; then
          return 1
        fi
        printf '%s\n' "https://github.com/storytold/vectorcraft/releases/download/$tag/vectorcraft-''${tag#v}-linux-x86_64.AppImage"
      }

      if [ "$force" -eq 1 ] || [ ! -x "$app" ]; then
        mkdir -p "$data_dir"
        if ! url="$(resolve_url)"; then
          echo "vectorcraft: no se pudo resolver la última release (¿sin red?)" >&2
          exit 1
        fi
        tmp="$app.tmp.$$"
        trap 'rm -f "$tmp"' EXIT
        echo "vectorcraft: descargando el AppImage de la última release..." >&2
        curl -fL --retry 3 --retry-delay 2 -o "$tmp" "$url"
        chmod 0755 "$tmp"
        mv -f "$tmp" "$app"
        trap - EXIT
        # --update invalida la nota de versión anterior.
        rm -f "$data_dir/release"
        echo "vectorcraft: descarga completada" >&2
      fi

      # Icono del .desktop: está dentro de la imagen y no es visible sin
      # extraerla, así que se copia el PNG del repo a los iconos del usuario.
      # Secundario: si falla (sin red, ruta movida) el lanzador sigue siendo
      # usable y el .desktop cae al icono genérico del tema.
      icon_name="ai.storyteller.vectorcraft"
      icon_dir="''${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/256x256/apps"
      icon="$icon_dir/$icon_name.png"
      if [ ! -f "$icon" ]; then
        mkdir -p "$icon_dir"
        if curl -fsSL --retry 2 -o "$icon.tmp.$$" \
          "https://raw.githubusercontent.com/storytold/vectorcraft/main/assets/app-icon/hicolor/256x256/apps/$icon_name.png"; then
          mv -f "$icon.tmp.$$" "$icon"
        else
          rm -f "$icon.tmp.$$"
        fi
      fi

      # Qué release está instalada. El asset redirige a un CDN cuya URL no
      # lleva el tag, así que se lee el redirect de /releases/latest: una
      # petición HEAD, sin API, sin token y sin fijar versión en el repo.
      if [ ! -f "$data_dir/release" ]; then
        latest="$(curl -fsIL -o /dev/null -w '%{url_effective}' \
          "${releasesLatest}" || true)"
        tag="$(printf '%s' "$latest" | sed -n 's#.*/tag/\([^/]*\)$#\1#p')"
        printf '%s\n' "''${tag:-desconocida}" > "$data_dir/release"
        echo "vectorcraft: instalado ($tag)" >&2
      fi

      exec appimage-run "$app" "$@"
    '';
  };
in
symlinkJoin {
  name = "vectorcraft";
  paths = [ launcher ];

  # El AppImage trae su propio .desktop, pero vive dentro de la imagen y solo
  # sería visible tras extraerla. Este entra al catálogo del sistema para que
  # aparezca en loon-launch (Super+Space) y en el buscador.
  #
  # El nombre del archivo es el app_id que reporta la ventana en Wayland
  # (verificado con `niri msg windows`): así el compositor asocia ventana,
  # icono y lanzador. Con un nombre distinto (p. ej. `vectorcraft.desktop`) la
  # app aparecería en la barra con el icono genérico. Sin `MimeType`: no se
  # captura ninguna asociación de archivos, eso es responsabilidad de theme.nix.
  postBuild = ''
    mkdir -p "$out/share/applications"
    cat > "$out/share/applications/ai.storyteller.vectorcraft.desktop" <<EOF
    [Desktop Entry]
    Type=Application
    Name=VectorCraft
    GenericName=Vector Illustration
    Comment=Open-source vector illustration (Illustrator alternative)
    Exec=$out/bin/vectorcraft %F
    Icon=ai.storyteller.vectorcraft
    Terminal=false
    StartupWMClass=ai.storyteller.vectorcraft
    Categories=Graphics;2DGraphics;VectorGraphics;
    EOF
  '';

  meta = {
    description = "Editor de ilustración vectorial (VectorCraft) como launcher mutable";
    homepage = "https://github.com/storytold/vectorcraft";
    license = with lib.licenses; [ mit asl20 ];
    platforms = lib.platforms.linux;
    mainProgram = "vectorcraft";
  };
}
