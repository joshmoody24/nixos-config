{ writers, python3Packages }:

writers.writePython3Bin "morse-mouse" {
  libraries = [ python3Packages.evdev ];
  # E231/E501: the Morse table reads best as a few codes per line.
  # W503: breaking before `and` is the style formatters use now.
  flakeIgnore = [ "E231" "E501" "W503" ];
} (builtins.readFile ./morse-mouse.py)
