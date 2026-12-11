# Sunshine en saitina: host de streaming para Moonlight en la Switch.
# Recupera la receta que vivía en hosts/nixos-pc/sunshine.nix (retirado con
# ese host), reducida a lo esencial: escritorio completo, captura KMS bajo
# niri y encoder automático. Sin la segunda instancia por Tailscale, sin el
# stream exclusivo de Dolphin ni el guardián de audio de aquella época.
{ ... }:

{
  services.sunshine = {
    enable = true;
    autoStart = true;
    # Abre los puertos de Sunshine en el firewall (GUI 47990, host 47989,
    # vídeo 47998-48010). Pensado para la LAN de casa.
    openFirewall = true;
    # niri no es wlroots: la captura KMS necesita CAP_SYS_ADMIN sin correr
    # todo Sunshine como root (el módulo instala un wrapper mínimo).
    capSysAdmin = true;

    settings = {
      sunshine_name = "saitina";
      address_family = "both";
      capture = "kms";
      # Sin encoder fijado: Sunshine prueba NVENC y cae a lo que el driver
      # 580 de la GTX 1070 (Pascal) soporte. En la RTX 3060 del host anterior
      # hubo que forzar Vulkan porque libcuda no resolvía; aquí se ajusta
      # solo si el journal muestra que el automático falla.
    };

    applications.apps = [
      {
        name = "Desktop";
        image = "desktop.png";
      }
    ];
  };

  # El servicio de usuario solo debe correr en la sesión de saito.
  systemd.user.services.sunshine.unitConfig.ConditionUser = "saito";

  # El grupo input ya lo declara platform.nix en este host (Joy-Con);
  # Sunshine lo usa para los gamepads virtuales (uinput).
}
