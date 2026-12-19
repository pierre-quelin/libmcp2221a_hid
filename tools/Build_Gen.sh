#!/bin/sh

# Prefer Description.xml variant (respects pre-set BUILD_TARGET)
if [ -f "${0%/*}/../Description.xml" ] && [ -f "${0%/*}/ResolveDescription.sh" ] && [ -f "${0%/*}/Dependencies.py" ] ; then
   # shellcheck source=ResolveDescription.sh
   . "${0%/*}/ResolveDescription.sh" || exit 1
elif [ -z "$BUILD_TARGET" ] ; then
   export BUILD_TARGET=linux-x86_64-trixie
   echo "unspecified BUILD_TARGET using [$BUILD_TARGET]"
fi

if [ -z "$BUILD_TARGET" ] ; then
   echo "[ERROR] BUILD_TARGET not set after Description resolve" >&2
   exit 1
fi
export BUILD_TARGET

TARGET=libmcp2221a_hid

if [ -n "$CMAKE_PRESET" ] ; then
   ROOT_DIR="$(cd "${0%/*}/.." && pwd)"
   mkdir -p "${ROOT_DIR}/dist"
   cmake --preset "$CMAKE_PRESET" || exit 1
   cmake --build --preset "$CMAKE_PRESET" --target "$TARGET" --parallel "$(nproc)" || exit 1
   BIN_DIR="${ROOT_DIR}/build/${CMAKE_PRESET}"
   cmake --install "$BIN_DIR" || exit 1
   exit 0
fi

if [ ! -d ${0%/*}/../build ] ; then
{
   echo "mkdir ${0%/*}/../build"
   mkdir ${0%/*}/../build
}
fi
if [ ! -d ${0%/*}/../dist ] ; then
{
   echo "mkdir ${0%/*}/../dist"
   mkdir ${0%/*}/../dist
}
fi

cd ${0%/*}/../build

if [ ! -f CMakeCache.txt ] ; then
    cmake -G "Unix Makefiles" ..
    if [ $? -ne 0 ]; then
    exit 1;
    fi
else
    cmake ..
    if [ $? -ne 0 ]; then
    exit 1;
    fi
fi

cmake --build . --target "$TARGET" -- -j`nproc`
if [ $? -ne 0 ]; then
   exit 1;
fi

cmake --install .
if [ $? -ne 0 ]; then
   exit 1;
fi
