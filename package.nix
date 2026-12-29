{ lib
, stdenv
, src
, makeWrapper
, glslang
, vulkan-headers
, vulkan-loader
, curl
, coreutils
, modelDir ? "/var/lib/q36/gguf"
}:

let
  defaultModel = "${modelDir}/Qwen4-35B-A3B-UD-IQ2_XXS-00001-of-00002.gguf";
  programs = [ "q36" "q36-server" "q36-agent" "q36-bench" "q36-eval" ];
in
stdenv.mkDerivation {
  pname = "q36";
  version = "unstable-${src.shortRev or "dirty"}";
  inherit src;

  nativeBuildInputs = [ makeWrapper glslang ];
  buildInputs = [ vulkan-headers vulkan-loader ];

  postPatch = ''
    patchShebangs glslc download_model.sh

    # Upstream loads shaders relative to the current directory.
    substituteInPlace q36_vulkan.c --replace-fail \
      'if (!getcwd(q36_vk.shader_root, sizeof(q36_vk.shader_root)))' \
      "if (snprintf(q36_vk.shader_root, sizeof(q36_vk.shader_root), \"%s\", \"$out/share/q36\") < 0)"

    # The downloader must not create a symlink next to itself in the store.
    substituteInPlace download_model.sh --replace-fail \
      'elif [ "$LINK_MODEL" -eq 1 ]; then' \
      'elif false; then'
  '';

  buildPhase = ''
    runHook preBuild
    # BC-250 CPU is Zen 2. Nix ignores -march=native.
    make -j$NIX_BUILD_CORES ${toString programs} \
      NATIVE_CPU_FLAG=-march=znver2 \
      VULKAN_CFLAGS=-DQ36_VULKAN_REQUIRE_BC250
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p $out/bin $out/libexec/q36 $out/share/q36/vulkan
    cp vulkan/*.spv $out/share/q36/vulkan/
    cp -r dir-steering $out/share/q36/

    for p in ${toString programs}; do
      install -m755 $p $out/libexec/q36/$p
      # A later -m on the command line overrides this one.
      makeWrapper $out/libexec/q36/$p $out/bin/$p \
        --add-flags '-m "''${Q36_MODEL:-${defaultModel}}"'
    done

    install -m755 download_model.sh $out/libexec/q36/download_model.sh
    makeWrapper $out/libexec/q36/download_model.sh $out/bin/q36-download-model \
      --set-default Q36_GGUF_DIR ${modelDir} \
      --prefix PATH : ${lib.makeBinPath [ curl coreutils ]}
    runHook postInstall
  '';

  meta = {
    description = "Narrow native inference engine, Vulkan build for the AMD BC-250";
    homepage = "https://github.com/Ninnix/q36";
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "q36";
  };
}
