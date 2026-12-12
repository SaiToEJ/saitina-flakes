# Prevención del silencio de la capturadora USB3 Video (345f:2131): su
# firmware nace con el switch de la entrada de audio digital en off en cada
# enumeración USB, así que hay vídeo pero no llega audio a OBS. Al aparecer
# la tarjeta de sonido, udev enciende ese switch con usb3-capture-audio
# (pkgs/usb3-capture-audio), antes de que OBS abra la fuente.
{ pkgs, ... }:

let
  usb3CaptureAudio = pkgs.callPackage ../../pkgs/usb3-capture-audio { };
in
{
  # En systemPackages para que el store path referenciado por la regla udev
  # quede dentro de la clausura del sistema y no dependa solo del texto.
  environment.systemPackages = [ usb3CaptureAudio ];

  services.udev.extraRules = ''
    SUBSYSTEM=="sound", KERNEL=="controlC*", ATTRS{idVendor}=="345f", ATTRS{idProduct}=="2131", RUN+="${usb3CaptureAudio}/bin/usb3-capture-audio"
  '';
}
