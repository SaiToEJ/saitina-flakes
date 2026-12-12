# Enciende el interruptor de la entrada de audio digital (HDMI) de la
# capturadora UltraSemi USB3 Video (345f:2131). El firmware de la tarjeta lo
# deja en off en cada enumeración USB: sin esto entrega vídeo pero silencio
# digital por USB, y ni OBS ni PipeWire pueden verlo (la ruta ALSA no expone
# control de volumen hardware a PipeWire). Lo invoca una regla udev de
# hosts/saitina/capture-audio.nix; también sirve a mano:
#
#   usb3-capture-audio
#
# La tarjeta se localiza por su enlace estable en /dev/snd/by-id (el
# número de tarjeta C<N> cambia entre enumeraciones) y se reintenta unos
# segundos porque udev puede correr antes de que exista el enlace.
{ writeShellApplication
, alsa-utils
, bash
, coreutils
, gnugrep
, runCommand
}:

let
  usb3CaptureAudio = writeShellApplication {
    name = "usb3-capture-audio";
    runtimeInputs = [ alsa-utils coreutils ];
    text = ''
      byid_dir="''${USB3_CAPTURE_SND_BYID_DIR:-/dev/snd/by-id}"

      for _ in $(seq 1 50); do
        for link in "$byid_dir"/usb-UltraSemi_*_Video_20413356-02; do
          [ -e "$link" ] || continue
          target="$(readlink "$link")"
          card="''${target##*controlC}"
          if [[ "$card" =~ ^[0-9]+$ ]]; then
            "''${USB3_CAPTURE_AMIXER:-amixer}" -c "$card" sset 'Digital In' cap
            exit 0
          fi
        done
        sleep 0.2
      done

      echo "usb3-capture-audio: no apareció la tarjeta UltraSemi en $byid_dir" >&2
      exit 1
    '';
  };

  focusedTests =
    runCommand "usb3-capture-audio-tests" {
      nativeBuildInputs = [ bash coreutils gnugrep ];
    } ''
      work="$(mktemp -d)"
      mkdir -p "$work/by-id" "$work/bin" "$work/snd"
      touch "$work/snd/controlC999"
      ln -s ../snd/controlC999 "$work/by-id/usb-UltraSemi_USB3_Video_20413356-02"
      cat > "$work/bin/amixer" <<'EOF'
      #!/bin/sh
      echo "$@" >> "$AMIXER_LOG"
      EOF
      chmod +x "$work/bin/amixer"
      AMIXER_LOG="$work/log" \
      USB3_CAPTURE_SND_BYID_DIR="$work/by-id" \
      USB3_CAPTURE_AMIXER="$work/bin/amixer" \
      ${usb3CaptureAudio}/bin/usb3-capture-audio
      grep -qx -- '-c 999 sset Digital In cap' "$work/log"
      touch "$out"
    '';
in
usb3CaptureAudio.overrideAttrs (old: {
  passthru = (old.passthru or { }) // {
    tests = (old.passthru.tests or { }) // {
      focused = focusedTests;
    };
  };
})
