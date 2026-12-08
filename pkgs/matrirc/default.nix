# pkgs/matrirc/default.nix
#
# matrirc is not in nixpkgs. Upstream is github.com/martinetd/matrirc; the rev
# below is pawelb0's fork, which is the one that adds what we actually need:
#   - backfill_read_messages / show_reply_ids (config.toml)
#   - MATRIRC_BIND and MATRIRC_ATTACH_BIND (the attachment proxy)
# Pin the rev: without it a first connect replays up to 1000 events per room
# into soju, which shows up in Halloy as a wall of old messages.
#
# No git dependencies in Cargo.lock, so cargoLock.lockFile is enough (no
# cargoHash / vendorHash to maintain).
{ lib
, rustPlatform
, fetchFromGitHub
, pkg-config
, sqlite
}:

rustPlatform.buildRustPackage rec {
  pname = "matrirc";
  # Crate version at the pinned rev (Cargo.toml says 0.3.0, rev dated 2026-10-21)
  version = "0.3.0-unstable-2026-10-21";

  src = fetchFromGitHub {
    owner = "pawelb0";
    repo = "matrirc";
    rev = "5157a98c106c8f5611a2fe64488529c3b8e52bdf";
    hash = "sha256-ROUjRa6Tw0q2QgsBd5z18bX+5QIf2KuC+C7ULMyRhHo=";
  };

  # Lockfile ships in the source tree at the pinned rev; taking it from src means
  # it can never drift from the code that needs it.
  cargoLock.lockFile = "${src}/Cargo.lock";

  # doctests are slow and prove nothing here; the crate has real tests, keep them
  doCheck = true;

  nativeBuildInputs = [ pkg-config ];
  # libsqlite3-sys links against a system sqlite unless its "bundled" feature is
  # enabled; providing the nixpkgs sqlite makes the build host-independent.
  buildInputs = [ sqlite ];

  meta = {
    description = "Local IRC server that bridges to a Matrix homeserver";
    homepage = "https://github.com/pawelb0/matrirc";
    license = lib.licenses.gpl3Plus;
    mainProgram = "matrirc";
    platforms = lib.platforms.linux;
  };
}
