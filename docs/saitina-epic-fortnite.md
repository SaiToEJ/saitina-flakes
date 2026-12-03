# Fortnite en Epic Launcher (Flatpak) reproducible en saitina
Estado: T1, T2 y T3 hechos y aplicados; falta T4 (prueba de Fortnite por el usuario) para cerrar. No mergear sin T4.
Objetivo: lo que hoy vive a mano en `~/.var/app/com.epicgames.launcher` y `~/.local/share/umu` queda declarado en NixOS.
Host: `hosts/saitina` (exclusivo). Verificación final: Fortnite abre y juega tras reinstalar/reiniciar.

## Pendiente (continuar en la máquina saitina)
Rama `feat/epic-fortnite-reproducible`. Los escritores automáticos fallaron tres veces; estos pasos se hacen en local en saitina.

1. T2: en `hosts/saitina/epic-fortnite.nix`, servicio `systemd.services.epic-ge-runtime` (oneshot, `User = "saito"`, `HOME = /home/saito`, `after = local-fs.target`, `wantedBy = multi-user.target`). Arma `~/.var/app/com.epicgames.launcher/data/com.epicgames.eglv2/compat/runtime/GE-Proton10-34` con `cp -a` desde `geRuntime`, escribe la marca `.nixos-epic-runtime` con la ruta del store y crea `~/.local/share/umu`. Si el directorio existe sin marca, no lo toca (es estado del usuario).
2. T3: en `hosts/saitina/gaming.nix`, añadir `filesystems=/home/saito/.local/share/umu/eac_runtime:ro` al override de `flatpak-declared-apps`. En el router de `epic-fortnite.nix`, cambiar el default de `PROTON_EAC_RUNTIME` a `$HOME/.local/share/umu/eac_runtime`.
3. T4: `nix-instantiate --parse`, `nix eval` del toplevel, `nixos-rebuild switch --flake .#saitina` (con sudo), reiniciar el launcher, y que el usuario pruebe Fortnite. Solo se da por bueno si el usuario confirma que juega.
4. Migrar el estado manual: `GE-Proton10-34` real (GE 11-6) a `GE-Proton10-34.stock`, `pfx.stock` y el router antiguo. Confirmar antes de borrar nada.
5. Commit, issue, PR (`Closes`), merge a `master` solo cuando T4 esté confirmado.


## Specs
S1: "hay que configurar eso para que sea reproducible con nixos revisalo"
S2: El runtime GE-Proton usado por el launcher sale de nixpkgs (`proton-ge-bin`, passthru `steamcompattool`), sin versión fijada a mano.
S3: El router `proton` (cd al directorio de Proton, `PROTON_EAC_RUNTIME` por defecto, UMU_ID desde umu-database.csv, sin logging) y `proton.epic` (el original de GE) se generan desde Nix.
S4: `eac_runtime` y `steamrt4` NO se copian a mano: los descarga umu en `~/.local/share/umu`. La sandbox del launcher recibe acceso de solo lectura a `~/.local/share/umu/eac_runtime`.
S5: El directorio `compat/runtime/GE-Proton10-34` del launcher es un directorio real escribible (el launcher escribe `EasyAntiCheat/Settings.json` dentro), con enlaces simbólicos a cada entrada del store. Si existe sin marca del módulo, NO se toca (es estado del usuario).
S6: El prefijo de Fortnite (5,1 GB) NO se versiona: lo crea Proton en el primer lanzamiento. Se verifica que un prefijo nuevo llega al mismo punto que el copiado.
S7: Los enlaces del prefijo copiado apuntaban a `/home/loonbac`; el módulo no los reproduce: no se copian prefijos entre equipos.
S8: Verificación: `nix build` del runtime, `nixos-rebuild dry-build --flake .#saitina`, y lanzamiento real de Fortnite tras el switch (lo confirma el usuario).

## Tasks
T1 [S2, S3] hosts/saitina/epic-fortnite.nix (nuevo): derivación que compone el runtime (proton.epic = original, proton = router, protonfixes/umu-database.csv). Route: local en saitina. Commit: pendiente.
T2 [S4, S5] hecho: `systemd.services.epic-ge-runtime` (oneshot, User=saito, HOME=/home/saito, after local-fs.target) arma `compat/runtime/GE-Proton10-34` con `cp -a` desde `geRuntime`, escribe `.nixos-epic-runtime` y crea `~/.local/share/umu`. Sin marca no toca el directorio. Verificado: unidad `active (exited)`, runtime con enlaces al store de GE-Proton11-1 y marca apuntando a `/nix/store/2i881gfr4dw55bfyfwldpinkydjih81a-epic-fortnite-ge-runtime`.
T3 [S4] hecho: `filesystems=/home/saito/Games/DATA;/home/saito/.local/share/umu/eac_runtime:ro` en el override, y el default de `PROTON_EAC_RUNTIME` del router ahora es `$HOME/.local/share/umu/eac_runtime`. Verificado en `/var/lib/flatpak/overrides/com.epicgames.launcher`.
T4 [S8] verificación: nix build, dry-build de saitina y prueba de lanzamiento (usuario). Route: parent. Commit: pendiente.

## Log
L1 (petición original del usuario, verbatim): "hay que configurar eso para que sea reproducible con nixos revisalo"
L2 (contexto): el usuario confirmó que Fortnite abre y juega con el estado manual actual (GE 11-6, router con cd y PROTON_EAC_RUNTIME, prefijo copiado).
L3 (hallazgo): nixpkgs trae GE-Proton11-1, no 11-6. Se prueba 11-1 antes de cualquier pin; un pin a 11-6 requiere autorización explícita del usuario.
L4 (hallazgo): el paquete `proton-ge-bin` directo es un aviso; el árbol real está en `passthru.steamcompattool`.
L7 (orquestador): el escritor de T2/T3 falló tres veces (dos colgados sin escribir, uno con provider_unavailable). El repo queda con T1 y el aviso; T2/T3 siguen pendientes.
L8 (T2/T3): implementados y aplicados en saitina. `nix build` del runtime OK, `nixos-rebuild dry-build` OK, switch aplicado (generación `cnjysk9iyq0b0zad9q5n1bgx7jf290gr`). Migración: el runtime manual se renombró a `GE-Proton10-34.manual-ge11-6` (no se borró nada); `GE-Proton10-34.stock` intacto.
L9 (pendiente T4): el runtime declarado es GE-Proton11-1 (nixpkgs), no 11-6. El usuario debe cerrar y reabrir el launcher y probar Fortnite; si 11-1 falla, se evalúa un pin autorizado a 11-6 o volver al runtime manual renombrado.
