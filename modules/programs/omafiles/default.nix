# Módulo "programs/omafiles": explorador de archivos GUI por defecto.
#
# El gestor por defecto es GNOME Files (Nautilus), decisión del usuario
# (2026-12-10): sustituye a omafiles, que era el predeterminado desde que
# este módulo cambió el manejador de `inode/directory`. El paquete de
# omafiles sigue definido en `pkgs/` y en el flake, pero ya no se instala
# ni se asocia como predeterminado.
#
# `file-roller` aporta la integración gráfica de archivos comprimidos y
# no depende de Nautilus. `gvfs` llega por modules/services/udisks2 y
# `programs.dconf` por modules/system, así que ninguno de los dos se
# declara aquí.
{ pkgs, ... }:

{
  environment.systemPackages = [
    pkgs.nautilus
    pkgs.file-roller
    pkgs.p7zip
  ];

  # Asociación MIME por defecto: GNOME Files abre `inode/directory`.
  xdg.mime.defaultApplications = {
    "inode/directory" = "org.gnome.Nautilus.desktop";
  };
}
