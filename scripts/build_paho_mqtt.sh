#!/usr/bin/env bash
# Build self-contained Eclipse Paho MQTT C (`paho-mqtt3cs` with static OpenSSL 3.5.0)
# for one of the 6 canonical Threaded Euphoria architectures:
#   linux-x64, linux-x86, linux-arm64, linux-arm, windows-x64, windows-x86
#
# Output:
#   $OUT_DIR/libpaho-mqtt3cs.so   (Linux)
#   $OUT_DIR/paho-mqtt3cs.dll     (Windows)
#   $OUT_DIR/cacert.pem           (Mozilla CA bundle from curl.se)
#
# OpenSSL 3.5.0 recipe matches EULibCurl/scripts/build_libcurl.sh so both TLS
# extensions share identical pinned crypto versions and zero external deps.

set -euo pipefail

PLATFORM="${1:?Usage: $0 <platform> [work_dir] [out_dir]}"
WORK_DIR="${2:-$(pwd)/build/${PLATFORM}}"
OUT_DIR="${3:-$(pwd)/dist-lib/${PLATFORM}}"
mkdir -p "$WORK_DIR" "$OUT_DIR"
WORK_DIR="$(cd "$WORK_DIR" && pwd)"
OUT_DIR="$(cd "$OUT_DIR" && pwd)"

OPENSSL_VER="3.5.0"
PAHO_VER="1.3.14"

JOBS="${BUILD_JOBS:-$(nproc 2>/dev/null || echo 2)}"
SRC_DIR="${WORK_DIR}/src"
DEPS_DIR="${WORK_DIR}/deps"
mkdir -p "$SRC_DIR" "$DEPS_DIR" "$OUT_DIR"

IS_WIN=0
OPENSSL_TARGET=""
CMAKE_SYS="Linux"
CMAKE_PROC=""
CROSS_PREFIX=""
EXTRA_CFLAGS="-fPIC"
EXTRA_LDFLAGS=""

case "$PLATFORM" in
  linux-x64)
    OPENSSL_TARGET="linux-x86_64"
    CMAKE_SYS="Linux"
    CMAKE_PROC="x86_64"
    CROSS_PREFIX=""
    CC="x86_64-linux-gnu-gcc"
    AR="x86_64-linux-gnu-ar"
    RANLIB="x86_64-linux-gnu-ranlib"
    STRIP="x86_64-linux-gnu-strip"
    RC=""
    LIB_FILE="libpaho-mqtt3cs.so"
    ;;
  linux-x86)
    OPENSSL_TARGET="linux-x86"
    CMAKE_SYS="Linux"
    CMAKE_PROC="i686"
    CROSS_PREFIX="i686-linux-gnu-"
    CC="i686-linux-gnu-gcc"
    AR="i686-linux-gnu-ar"
    RANLIB="i686-linux-gnu-ranlib"
    STRIP="i686-linux-gnu-strip"
    RC=""
    EXTRA_CFLAGS="-fPIC -m32"
    EXTRA_LDFLAGS="-m32"
    LIB_FILE="libpaho-mqtt3cs.so"
    ;;
  linux-arm64)
    OPENSSL_TARGET="linux-aarch64"
    CMAKE_SYS="Linux"
    CMAKE_PROC="aarch64"
    CROSS_PREFIX="aarch64-linux-gnu-"
    CC="aarch64-linux-gnu-gcc"
    AR="aarch64-linux-gnu-ar"
    RANLIB="aarch64-linux-gnu-ranlib"
    STRIP="aarch64-linux-gnu-strip"
    RC=""
    LIB_FILE="libpaho-mqtt3cs.so"
    ;;
  linux-arm)
    OPENSSL_TARGET="linux-armv4"
    CMAKE_SYS="Linux"
    CMAKE_PROC="armv7l"
    CROSS_PREFIX="arm-linux-gnueabihf-"
    CC="arm-linux-gnueabihf-gcc"
    AR="arm-linux-gnueabihf-ar"
    RANLIB="arm-linux-gnueabihf-ranlib"
    STRIP="arm-linux-gnueabihf-strip"
    RC=""
    LIB_FILE="libpaho-mqtt3cs.so"
    ;;
  windows-x64)
    IS_WIN=1
    OPENSSL_TARGET="mingw64"
    CMAKE_SYS="Windows"
    CMAKE_PROC="x86_64"
    CROSS_PREFIX="x86_64-w64-mingw32-"
    CC="x86_64-w64-mingw32-gcc"
    AR="x86_64-w64-mingw32-ar"
    RANLIB="x86_64-w64-mingw32-ranlib"
    STRIP="x86_64-w64-mingw32-strip"
    RC="x86_64-w64-mingw32-windres"
    EXTRA_CFLAGS="-D_WIN32_WINNT=0x0600"
    EXTRA_LDFLAGS="-static-libgcc"
    LIB_FILE="paho-mqtt3cs.dll"
    ;;
  windows-x86)
    IS_WIN=1
    OPENSSL_TARGET="mingw"
    CMAKE_SYS="Windows"
    CMAKE_PROC="i686"
    CROSS_PREFIX="i686-w64-mingw32-"
    CC="i686-w64-mingw32-gcc"
    AR="i686-w64-mingw32-ar"
    RANLIB="i686-w64-mingw32-ranlib"
    STRIP="i686-w64-mingw32-strip"
    RC="i686-w64-mingw32-windres"
    EXTRA_CFLAGS="-D_WIN32_WINNT=0x0600"
    EXTRA_LDFLAGS="-static-libgcc"
    LIB_FILE="paho-mqtt3cs.dll"
    ;;
  *)
    echo "Unknown platform: $PLATFORM" >&2
    exit 1
    ;;
esac

fetch_and_extract() {
  local name="$1" url="$2" archive="$3"
  if [ ! -d "${SRC_DIR}/${name}" ]; then
    echo "=== Fetching ${name} ==="
    curl -fsSL "$url" -o "${SRC_DIR}/${archive}"
    mkdir -p "${SRC_DIR}/${name}"
    tar -xf "${SRC_DIR}/${archive}" -C "${SRC_DIR}/${name}" --strip-components=1
  fi
}

CMAKE_RC_OPT=()
if [ -n "$RC" ]; then
  CMAKE_RC_OPT=("-DCMAKE_RC_COMPILER=${RC}")
fi

# 1. OpenSSL 3.5.0 (static, matching EULibCurl)
if [ ! -f "${DEPS_DIR}/lib/libssl.a" ] || [ ! -f "${DEPS_DIR}/lib/libcrypto.a" ]; then
  fetch_and_extract "openssl" \
    "https://github.com/openssl/openssl/releases/download/openssl-${OPENSSL_VER}/openssl-${OPENSSL_VER}.tar.gz" \
    "openssl.tar.gz"
  echo "=== Building OpenSSL ${OPENSSL_VER} (${PLATFORM} -> ${OPENSSL_TARGET}) ==="
  mkdir -p "${WORK_DIR}/build-openssl"
  (
    cd "${WORK_DIR}/build-openssl"
    unset CC AR RANLIB LD
    OPENSSL_CROSS_OPT=()
    if [ -n "$CROSS_PREFIX" ]; then
      OPENSSL_CROSS_OPT=("--cross-compile-prefix=${CROSS_PREFIX}")
    fi
    perl "${SRC_DIR}/openssl/Configure" "$OPENSSL_TARGET" \
      "${OPENSSL_CROSS_OPT[@]}" \
      --prefix="$DEPS_DIR" \
      --libdir=lib \
      no-shared no-tests no-docs no-apps no-dso no-engine no-legacy no-quic no-module \
      "${EXTRA_CFLAGS}"
    make -j"$JOBS" build_libs
    make install_dev
  )
fi

# 2. Eclipse Paho MQTT C 1.3.14 (shared paho-mqtt3cs linking static OpenSSL)
fetch_and_extract "paho" \
  "https://github.com/eclipse-paho/paho.mqtt.c/archive/refs/tags/v${PAHO_VER}.tar.gz" \
  "paho.tar.gz"
echo "=== Building paho-mqtt3cs ${PAHO_VER} (${PLATFORM}) ==="

PAHO_EXTRA_CMAKE=()
if [ "$IS_WIN" -eq 1 ]; then
  PAHO_LINKER_FLAGS="-static-libgcc -Wl,--exclude-libs,ALL"
  PAHO_EXTRA_CMAKE+=(
    "-DCMAKE_C_STANDARD_LIBRARIES=-lws2_32 -lcrypt32 -lbcrypt -ladvapi32 -luser32 -lrpcrt4 -lkernel32"
  )
else
  PAHO_LINKER_FLAGS="${EXTRA_LDFLAGS} -Wl,--exclude-libs,ALL"
  PAHO_EXTRA_CMAKE+=(
    "-DCMAKE_C_STANDARD_LIBRARIES=-lpthread -ldl -lm -lrt"
  )
fi

cmake -S "${SRC_DIR}/paho" -B "${WORK_DIR}/build-paho" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_SYSTEM_NAME="$CMAKE_SYS" \
  -DCMAKE_SYSTEM_PROCESSOR="$CMAKE_PROC" \
  -DCMAKE_C_COMPILER="$CC" \
  -DCMAKE_AR="$(command -v "$AR")" \
  -DCMAKE_RANLIB="$(command -v "$RANLIB")" \
  "${CMAKE_RC_OPT[@]}" \
  -DCMAKE_PREFIX_PATH="$DEPS_DIR" \
  -DCMAKE_C_FLAGS="-O2 -std=gnu17 ${EXTRA_CFLAGS}" \
  -DCMAKE_SHARED_LINKER_FLAGS="$PAHO_LINKER_FLAGS" \
  -DBUILD_SHARED_LIBS=ON \
  -DPAHO_WITH_SSL=TRUE \
  -DPAHO_BUILD_SHARED=TRUE \
  -DPAHO_BUILD_STATIC=FALSE \
  -DPAHO_BUILD_SAMPLES=FALSE \
  -DPAHO_BUILD_DOCUMENTATION=FALSE \
  -DPAHO_ENABLE_TESTING=FALSE \
  -DPAHO_ENABLE_CPACK=FALSE \
  -DOPENSSL_USE_STATIC_LIBS=TRUE \
  -DOPENSSL_ROOT_DIR="$DEPS_DIR" \
  -DOPENSSL_INCLUDE_DIR="${DEPS_DIR}/include" \
  -DOPENSSL_SSL_LIBRARY="${DEPS_DIR}/lib/libssl.a" \
  -DOPENSSL_CRYPTO_LIBRARY="${DEPS_DIR}/lib/libcrypto.a" \
  "${PAHO_EXTRA_CMAKE[@]}"

cmake --build "${WORK_DIR}/build-paho" --target paho-mqtt3cs -j"$JOBS"

if [ "$IS_WIN" -eq 1 ]; then
  BUILT_LIB="$(find "${WORK_DIR}/build-paho" -type f -name '*paho-mqtt3cs*.dll' | head -n1)"
  test -n "$BUILT_LIB"
  cp "$BUILT_LIB" "${OUT_DIR}/${LIB_FILE}"
  "$STRIP" --strip-unneeded "${OUT_DIR}/${LIB_FILE}"
else
  BUILT_LIB="$(find "${WORK_DIR}/build-paho" -type f -name 'libpaho-mqtt3cs.so.*' | sort | tail -n1)"
  test -n "$BUILT_LIB"
  cp "$BUILT_LIB" "${OUT_DIR}/${LIB_FILE}"
  "$STRIP" --strip-unneeded "${OUT_DIR}/${LIB_FILE}"
fi

# 3. Bundle Mozilla CA certificates
echo "=== Downloading cacert.pem ==="
curl -fsSL "https://curl.se/ca/cacert.pem" -o "${OUT_DIR}/cacert.pem"

echo "=== Built ${OUT_DIR}/${LIB_FILE} ==="
ls -lh "${OUT_DIR}"
