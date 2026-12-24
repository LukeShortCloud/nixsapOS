{ lib
, stdenv
, fetchurl
, boost
, cmake
, doxygen
, fuse3
, graphviz
, pkg-config
}:

stdenv.mkDerivation rec {
  pname = "fatx";
  version = "1.19";

  src = fetchurl {
    url = "https://sourceforge.net/projects/fatx/files/${pname}-${version}.tar.gz";
    sha256 = "5cc962ffeef1b67c5e8aebad523693de1fbb0380c386872921d05d07faced12f";
  };

  sourceRoot = ".";

  nativeBuildInputs = [
    cmake
    doxygen
    graphviz
    pkg-config
  ];

  buildInputs = [
    boost
    fuse3
  ];

  postPatch = ''
    substituteInPlace CMakeLists.txt \
      --replace-fail SBIN BIN \
      --replace-fail sbin bin
    substituteInPlace scripts/FindFUSE3.cmake \
      --replace-fail 'set(FUSE3_INCLUDE_DIRS "")' ""
  '';

  cmakeFlags = [
    "-DFUSE3_INCLUDE_DIRS=${fuse3.dev}/include/fuse3"
  ];

  # Upstream ctest suite mounts via /dev/fuse, which is unavailable in the Nix build sandbox.
  doCheck = false;

  meta = with lib; {
    description = "Xbox FATX file system support for Linux";
    homepage = "https://sourceforge.net/projects/fatx";
    license = licenses.gpl3Plus;
    platforms = platforms.linux;
  };
}
