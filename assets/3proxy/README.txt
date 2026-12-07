NueroVPN — 3proxy Binary Placement
====================================

The 3proxy binary is NOT included in this repository.
You must download it separately and place it here before building.

Download
--------
Official releases: https://github.com/3proxy/3proxy/releases

Place the binary here:
  assets/3proxy/3proxy        (Linux)
  assets/3proxy/3proxy.exe    (Windows)

Linux quick setup
-----------------
  VERSION=0.9.5
  wget https://github.com/3proxy/3proxy/releases/download/${VERSION}/3proxy-${VERSION}.tar.gz
  tar xzf 3proxy-${VERSION}.tar.gz
  cd 3proxy-${VERSION}
  make -f Makefile.Linux
  cp bin/3proxy /path/to/neuro-node/assets/3proxy/3proxy
  chmod +x /path/to/neuro-node/assets/3proxy/3proxy

Windows quick setup
-------------------
  Download the pre-built .exe from the releases page above.
  Copy 3proxy.exe to this directory.

Verify
------
  ./3proxy --version
  # Expected: 3proxy version 0.9.x

Why not bundle it?
------------------
  - Binaries in version control create large diffs and complicate auditing.
  - Platform-specific binaries must be downloaded for the target platform.
  - The README keeps the intention clear without committing a binary blob.

After placing the binary
-------------------------
  The build system will include it via the flutter asset bundle automatically
  (pubspec.yaml already declares assets/3proxy/ as an asset path).
  Run: flutter build windows --release  OR  flutter build linux --release
