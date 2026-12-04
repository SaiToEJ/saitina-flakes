# Servicio Tailscale: red privada mesh entre dispositivos (VPN WireGuard).
# Tras el rebuild: `sudo tailscale up` para autenticar y unir la máquina a la tailnet.
#
# El bypass por túnel SSH (`services.ts-bypass`) se retiró el 2026-11-13: su
# único consumidor era `hosts/loon-laptop`, que ya no existe, y con él cayeron
# `pkgs/ts-bypass`, la unidad `ts-bypass-tunnel`, el `knownHosts` de su VPS y
# los tres helpers de estado del `let` anterior. Tailscale queda tal cual:
# solo se activa el servicio.
#
# El paquete llega por `specialArgs` desde el canal unstable (1.104.x) porque
# 26.05 se quedo en 1.98. Es un binario Go estatico: no arrastra el resto del
# sistema ni exige mover nixpkgs. Si el argumento faltara, se usa el de nixpkgs.
{ tailscale ? null, pkgs, ... }:

{
  services.tailscale = {
    enable = true;
    package = if tailscale != null then tailscale else pkgs.tailscale;
  };
}
