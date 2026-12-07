{ lib, python3Packages, fetchFromGitHub, wrapGAppsHook3, gobject-introspection
, gtk3, at-spi2-core, gtk-layer-shell, grim }:

python3Packages.buildPythonApplication rec {
  pname = "hints";
  version = "0.1.1";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "AlfredoSequeida";
    repo = "hints";
    rev = version;
    hash = "sha256-JhHoXnZeGBu9m2o3cRUky6Nc5uSc1DkS9V8420jEw+o=";
  };

  patches = [
    ./hints-close-on-focus-loss.patch
    ./hints-scroll-on-focused-output.patch
    ./hints-resize-reused-overlay.patch
    ./hints-opencv-scaled-outputs.patch
    ./hints-overlay-ignores-bars.patch
    ./hints-close-replaced-mouse.patch
  ];

  # Its install hook writes a hintsd unit into $HOME; home-manager owns that unit.
  postPatch = ''
    substituteInPlace setup.py \
      --replace-fail 'cmdclass={"install": PostInstallCommand},' ""
  '';

  build-system = [ python3Packages.setuptools ];

  dependencies = with python3Packages; [
    pygobject3
    pycairo
    pillow
    pyscreenshot
    opencv4
    numpy
    evdev
    dbus-python
    rich
  ];

  pythonRelaxDeps = [ "PyGObject" ];
  pythonRemoveDeps = [ "opencv-python" ];

  nativeBuildInputs = [ wrapGAppsHook3 gobject-introspection ];
  buildInputs = [ gtk3 at-spi2-core gtk-layer-shell ];

  dontWrapGApps = true;
  # pyscreenshot finds grim on PATH for the OpenCV fallback's screenshots.
  preFixup = ''
    makeWrapperArgs+=("''${gappsWrapperArgs[@]}" --prefix PATH : ${lib.makeBinPath [ grim ]})
  '';

  meta = {
    description = "Vimium-style keyboard hints for clicking anywhere on the Linux desktop";
    homepage = "https://github.com/AlfredoSequeida/hints";
    license = lib.licenses.gpl3Only;
    mainProgram = "hints";
  };
}
