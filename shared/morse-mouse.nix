{ pkgs, lib, ... }:

# Reading the mouse needs the udev rule that scripts/ubuntu/setup-helpers/framework.sh installs.
{
  home.packages = [ pkgs.morse-mouse ];

  systemd.user.services.morse-mouse = {
    Unit = {
      Description = "Type with the mouse in Morse code";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = lib.getExe pkgs.morse-mouse;
      Restart = "always";
      RestartSec = 1;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
}
