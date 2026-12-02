{ stdenv, fetchurl, autoPatchelfHook }:

stdenv.mkDerivation rec {
  pname = "tsrs";
  version = "7.1.0-beta.tsrs8";

  src = fetchurl {
    url = "https://registry.npmjs.org/@tsrs/linux-x64-gnu/-/linux-x64-gnu-${version}.tgz";
    hash = "sha512-sXVb2+gGVC/uJykt0LznsTJSceOrr4JSs/8o5kUUEH2tCQRPOP9s1yEz9L9SI5R84WG1AJ/OgBbQ3U8gVDqrsA==";
  };

  nativeBuildInputs = [ autoPatchelfHook ];
  buildInputs = [ stdenv.cc.cc.lib ];

  # tsrs reads the lib.*.d.ts files from beside its own binary.
  installPhase = ''
    mkdir -p $out/lib/tsrs $out/bin
    cp tsrs lib*.d.ts $out/lib/tsrs/
    ln -s $out/lib/tsrs/tsrs $out/bin/tsrs
  '';

  meta = {
    description = "TypeScript 7 compiler and language server, ported to Rust";
    homepage = "https://blog.cloudflare.com/typescript-rust-port/";
    platforms = [ "x86_64-linux" ];
    mainProgram = "tsrs";
  };
}
