{ pkgs, lib, ... }:

{
  home.packages = [ pkgs.hints ];

  # hints asks this daemon to move and click the virtual mouse, and it draws the
  # overlay, so it needs the session's display.
  systemd.user.services.hintsd = {
    Unit = {
      Description = "hints mouse daemon";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = lib.getExe' pkgs.hints "hintsd";
      Restart = "always";
      RestartSec = 1;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
}
