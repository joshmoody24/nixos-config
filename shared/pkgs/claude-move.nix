{ writeShellApplication, rsync, jq }:

# ssh and claude come from the user's PATH: the system ssh reads the same
# config as everything else, and claude must be the version home.nix installs.
writeShellApplication {
  name = "claude-move";
  runtimeInputs = [ rsync jq ];
  text = builtins.readFile ./claude-move.sh;
}
