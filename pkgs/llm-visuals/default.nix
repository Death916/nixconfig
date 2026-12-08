# pkgs/llm-visuals/default.nix
# Live terminal dashboard for a locally running LLM (tok/s, TTFT, GPUs,
# context, MTP acceptance, layer and MoE expert activity). Reads llama.cpp,
# vLLM, SGLang, Ollama, Strata, TabbyAPI and others; no network egress except
# the opt-in --export-listen server.
#
# Audited 2026-12-07 (rev 7a241dd): no keylogging, no telemetry, standard
# crates only. Process spawns are nvidia-smi/xpu-smi/sysctl/notify-send and
# the optional python bridge (transformers attention view).
{
  lib,
  rustPlatform,
  fetchFromGitHub,
  sqlite,
  coreutils,
  gnused,
  gnugrep,
}:

rustPlatform.buildRustPackage {
  pname = "llm-visuals";
  version = "0.14.0-unstable-2026-11-29";

  src = fetchFromGitHub {
    owner = "DingoOz";
    repo = "llm-visuals";
    rev = "7a241dd2eb51babeef8ed57c96fdbf7870e74e37";
    hash = "sha256-AWVPVhYK+TTyB8mwDKBb4Ni9y5SIAsmdOUCDQD+xCQE=";
  };

  # Local patches (kept in ./patches, applied by stdenv):
  #   strata-expert-cache — read Strata's expert-cache counters from /metrics
  #   and show an EXPERT CACHE panel instead of "dense model"; also recognises
  #   `python -m serve.server --engine strata` so the model's GGUF is found and
  #   LAYERS shows the real count (40), not 1.
  patches = [ ./patches/strata-expert-cache.patch ];

  # crates.io only, no git or path dependencies, so no outputHashes are needed
  # and there is no cargoHash to fill in. Keep this copy in step with the src
  # rev above (cp Cargo.lock pkgs/llm-visuals/Cargo.lock).
  cargoLock.lockFile = ./Cargo.lock;

  # rusqlite is built with its bundled SQLite (features = ["bundled"]), but the
  # link line still asks for -lsqlite3; point it at nixpkgs' sqlite instead of
  # relying on the crate's own library, so the store path is hashed and the
  # binary gets a RUNPATH from the build input.
  buildInputs = [ sqlite ];

  # Wrap the binary: when a Studio-managed Strata server is running, attach to
  # its native engine with the per-launch API key from the run config (Strata
  # answers /metrics and /v1/models with 401 otherwise, and auto-detection
  # otherwise lands on Studio's own wrapper process). With no Strata running
  # it execs the plain binary, so every other engine is unaffected.
  postInstall = ''
    mv $out/bin/llm-visuals $out/bin/.llm-visuals
    sed -e "s|@real@|$out/bin/.llm-visuals|" \
        -e "s|@path@|${lib.makeBinPath [ coreutils gnused gnugrep ]}|" \
        ${./strata-wrapper.sh} > $out/bin/llm-visuals
    chmod 755 $out/bin/llm-visuals
  '';

  meta = {
    description = "Live terminal dashboard for a locally running LLM: throughput, GPUs, context, MTP acceptance, layer and expert activity";
    homepage = "https://github.com/DingoOz/llm-visuals";
    license = lib.licenses.mit;
    mainProgram = "llm-visuals";
    platforms = lib.platforms.linux;
  };
}
