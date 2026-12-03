# Fortnite en Epic Launcher (Flatpak) reproducible en saitina
Estado: PENDIENTE (T1 hecho; T2, T3, T4 y migración pendientes). No cerrar ni mergear sin completarlas.
Objetivo: lo que hoy vive a mano en `~/.var/app/com.epicgames.launcher` y `~/.local/share/umu` queda declarado en NixOS.
Host: `hosts/saitina` (exclusivo). Verificación final: Fortnite abre y juega tras reinstalar/reiniciar.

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
T1 [S2, S3] hosts/saitina/epic-fortnite.nix (nuevo): derivación que compone el runtime (proton.epic = original, proton = router, protonfixes/umu-database.csv). Route: writer. Commit: pendiente.
T2 [S4, S5] mismo módulo: servicio oneshot (User=saito, HOME=/home/saito) que arma `compat/runtime/GE-Proton10-34` con marca `.nixos-epic-runtime`, y asegura el directorio `~/.local/share/umu` (solo lectura para la sandbox). Route: writer. Commit: pendiente.
T3 [S4] hosts/saitina/gaming.nix: añadir `filesystems=/home/saito/.local/share/umu/eac_runtime:ro` al override del launcher. Route: writer. Commit: pendiente.
T4 [S8] verificación: nix build, dry-build de saitina y prueba de lanzamiento (usuario). Route: parent. Commit: pendiente.

## Log
L1 (petición original del usuario, verbatim): "hay que configurar eso para que sea reproducible con nixos revisalo"
L2 (contexto): el usuario confirmó que Fortnite abre y juega con el estado manual actual (GE 11-6, router con cd y PROTON_EAC_RUNTIME, prefijo copiado).
L3 (hallazgo): nixpkgs trae GE-Proton11-1, no 11-6. Se prueba 11-1 antes de cualquier pin; un pin a 11-6 requiere autorización explícita del usuario.
L4 (hallazgo): el paquete `proton-ge-bin` directo es un aviso; el árbol real está en `passthru.steamcompattool`.
L7 (orquestador): el escritor de T2/T3 falló tres veces (dos colgados sin escribir, uno con provider_unavailable). El repo queda con T1 y el aviso; T2/T3 siguen pendientes.
