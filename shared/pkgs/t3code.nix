{
  lib,
  stdenv,
  appimageTools,
  buildFHSEnv,
  fetchurl,
  makeBinaryWrapper,
  symlinkJoin,
  vulkan-loader,
  cloudflared,
  claude-code,
  codex,
  opencode,
  antigravity-cli,
  gh,
  glab,
  git,
  browser ? null,
}:

let
  pname = "t3code";
  version = "0.1.18";

  appimageSrc = fetchurl {
    url = "https://github.com/pingdotgg/t3code/releases/download/v${version}/T3-Code-x86_64.AppImage";
    hash = "sha512-OLr02+QfDqJSlPuqfU4MSW9+ORW86q02IsRk0eY0iIYzctLyk2Na5tT+HkB5pg2ZW6hT+WmPsXXdn3UDz0Pwdg==";
  };

  cliSrc = fetchurl {
    url = "https://github.com/pingdotgg/t3code/releases/download/v${version}/t3-${version}-linux-x64.tar.gz";
    sha256 = "f0e117ca1fd9319a6161db432f99db7f51ef26d59e1efdb5dd3001eab97f75b2";
  };

  appimageContents = appimageTools.extract {
    inherit pname version;
    src = appimageSrc;
  };

  desktop = appimageTools.wrapType2 {
    pname = "t3code-desktop";
    inherit version;
    src = appimageSrc;

    extraInstallCommands = ''
      desktopFile=$(find ${appimageContents} -maxdepth 1 -name '*.desktop' | head -n 1)
      if [ -n "$desktopFile" ]; then
        install -Dm444 "$desktopFile" "$out/share/applications/t3code.desktop"
        substituteInPlace "$out/share/applications/t3code.desktop" \
          --replace-fail 'Exec=AppRun' 'Exec=t3code-desktop'
      fi
      if [ -d ${appimageContents}/usr/share/icons ]; then
        cp -r ${appimageContents}/usr/share/icons "$out/share/icons"
      fi
    '';
  };

  cliFiles = stdenv.mkDerivation {
    pname = "t3code-cli-unwrapped";
    inherit version;
    src = cliSrc;

    # t3 embeds a JS bundle in the ELF binary; patchelf/strip breaks its offsets.
    dontStrip = true;
    dontPatchELF = true;

    installPhase = ''
      mkdir -p "$out"
      cp -r . "$out/"
    '';
  };

  cli = buildFHSEnv {
    pname = "t3";
    inherit version;
    targetPkgs = _: [ stdenv.cc.cc.lib vulkan-loader ];
    runScript = "${cliFiles}/t3";
  };

  runtimePackages = [
    claude-code
    codex
    opencode
    antigravity-cli
    gh
    glab
    git
  ];

  wrapperArgs = [
    "--prefix"
    "PATH"
    ":"
    (lib.makeBinPath runtimePackages)
    "--set-default"
    "T3CODE_CLOUDFLARED_PATH"
    (lib.getExe cloudflared)
    "--set-default"
    "T3CODE_TELEMETRY_ENABLED"
    "false"
  ]
  ++ lib.optionals (browser != null) [
    "--set-default"
    "T3CODE_BROWSER_PATH"
    (lib.getExe browser)
  ];
in
symlinkJoin {
  inherit pname version;
  paths = [ desktop cli ];
  nativeBuildInputs = [ makeBinaryWrapper ];

  postBuild = ''
    wrapProgram "$out/bin/t3" ${lib.escapeShellArgs wrapperArgs}
    wrapProgram "$out/bin/t3code-desktop" ${lib.escapeShellArgs wrapperArgs} \
      --set-default T3CODE_DESKTOP_LAUNCHER_PATH "$out/bin/t3code-desktop"
  '';

  meta = {
    description = "Minimal web GUI for coding agents (official release with T3 Connect)";
    homepage = "https://t3.codes";
    mainProgram = "t3code-desktop";
  };
}
