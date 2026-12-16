# Capacidad de juegos de saitina: Steam de nixpkgs, TwintailLauncher y el
# ecosistema Flatpak que necesita Fortnite (Epic Games Launcher + runtimes GL).
{ config, lib, pkgs, ... }:

let
  # Los runtimes GL de Flatpak se publican con la versión del driver separada
  # por guiones (580.196.07 -> 580-196-07).
  nvidiaFlatpakVer = builtins.replaceStrings [ "." ] [ "-" ] config.hardware.nvidia.package.version;

  # nixpkgs retiró `services.flatpak.packages`: los paquetes se instalan como
  # datos mutables fuera del store (política del repo), desde una unidad
  # idempotente que solo actúa si falta algo. Sin `--or-update`: un rebuild no
  # actualiza las apps; eso queda a petición del usuario.
  flatpakApps = [
    "com.epicgames.launcher"
  ]
  ++ lib.optionals config.hardware.nvidia.enabled [
    "runtime/org.freedesktop.Platform.GL.nvidia-${nvidiaFlatpakVer}/x86_64/1.4"
    "runtime/org.freedesktop.Platform.GL32.nvidia-${nvidiaFlatpakVer}/x86_64/1.4"
  ];

  # El sandbox de Flatpak no ve `/nix/store`: sin esto el runtime GE que arma
  # `epic-ge-runtime` queda con enlaces rotos y Fortnite muere con exit 127.
  # Se expone solo el árbol de GE (ver epic-fortnite.nix), en solo lectura.
  runtimeSandboxFs = lib.concatMapStringsSep ";" (p: "${p}:ro") config.epicFortnite.sandboxStorePaths;

in
{
  programs.steam.enable = true;

  programs.fuse.enable = true;

  # Epic Games Launcher corre en Flatpak; EAC v2 corre en el host, no dentro
  # del sandbox (de ahí el servicio `easyanticheat_eos`, ver ./eac.nix). Los
  # runtimes GL/GL32 de NVIDIA se derivan de la versión del driver para que
  # Flatpak nunca caiga en renderizado por CPU (`llvmpipe`).
  services.flatpak.enable = true;

  systemd.services.flatpak-declared-apps = {
    description = "Install the Flatpak apps and NVIDIA GL runtimes declared by saitina";
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    path = [ pkgs.flatpak ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      flatpak remote-add --system --if-not-exists flathub \
        https://dl.flathub.org/repo/flathub.flatpakrepo
      flatpak install --system --noninteractive flathub ${lib.escapeShellArgs flatpakApps}
      # Proton no debe heredar WAYLAND_DISPLAY: activa su driver Wayland y falla
      # sin display (nodrv_CreateWindow). Flatpak no permite esta clave por CLI,
      # asi que el override de sistema se escribe en cada arranque. Tambien da
      # acceso a la biblioteca de juegos: EAC necesita rutas reales, no el portal.
      install -d -m 0755 /var/lib/flatpak/overrides
      printf '[Context]\nunset-environment=WAYLAND_DISPLAY\nfilesystems=/home/saito/Games/HELL/Fortnite;/home/saito/.local/share/umu/eac_runtime:ro;%s\n' '${runtimeSandboxFs}' > /var/lib/flatpak/overrides/com.epicgames.launcher
    '';
  };

  environment.systemPackages = [
    (pkgs.callPackage ../../pkgs/twintaillauncher { })
    # Ryujinx (fork Ryubing que publica ryujinx.app): launcher mutable
    # estilo Lichii. La 1.3.3 de nixpkgs (pkgs.ryubing) no implementa los
    # comandos Prepo 10106/10107 y BOTW 1.9.0 crashea con
    # NotImplementedException; la 1.4.0 del sitio sí. Comparte
    # ~/.config/Ryujinx: config, keys, firmware y guardados se conservan.
    # Se actualiza con `ryujinx --update`, nunca en un rebuild.
    (pkgs.callPackage ../../pkgs/ryujinx { })
    # Eden (eden-emu/eden, canal estable de nixpkgs): convive con Ryujinx y
    # Lichii; se instala solo para comparar el desync de audio, no los reemplaza.
    pkgs.eden
  ];
}
