#!/bin/sh

# CMake path system vs custom
if [ -d /opt/cmake ] ; then
    CMAKE=/opt/cmake/bin/cmake
else
    CMAKE=cmake
fi

# Description.xml check (validate + recurse)
if [ -f "${0%/*}/../Description.xml" ] && [ -f "${0%/*}/ResolveDescription.sh" ] && [ -f "${0%/*}/Dependencies.py" ] ; then
   # shellcheck source=ResolveDescription.sh
   . "${0%/*}/ResolveDescription.sh" || exit 1
   if command -v python3 >/dev/null 2>&1 ; then
      _PY=python3
   elif command -v python >/dev/null 2>&1 ; then
      _PY=python
   else
      echo "[ERROR] Python 3 required for Description check" >&2
      exit 1
   fi
   $_PY "${0%/*}/Dependencies.py" -d "${0%/*}/../Description.xml" check || exit 1
fi

ROOT_DIR="$(cd "${0%/*}/.." && pwd)"
if [ -n "$CMAKE_PRESET" ] ; then
   BUILD_DIR="${ROOT_DIR}/build/${CMAKE_PRESET}"
else
   BUILD_DIR="${ROOT_DIR}/build"
fi
DIST_DIR="${ROOT_DIR}/dist"
REPORT_DIR="${ROOT_DIR}/build-check"

mkdir -p "${BUILD_DIR}" "${DIST_DIR}" "${REPORT_DIR}" "${REPORT_DIR}/cppcheck" || exit 1

if [ -n "$CMAKE_PRESET" ] ; then
   cd "${ROOT_DIR}" || exit 1
   ${CMAKE} --preset "${CMAKE_PRESET}" || exit 1
else
   cd "${BUILD_DIR}" || exit 1
   ${CMAKE} -G "Unix Makefiles" .. || exit 1
   cd "${ROOT_DIR}" || exit 1
fi

EXTRA_LIBS=""
if [ -f "${ROOT_DIR}/tools/cppcheck-thirdparty.cfg" ] ; then
   EXTRA_LIBS="--library=${ROOT_DIR}/tools/cppcheck-thirdparty.cfg"
fi

# shellcheck disable=SC2086
cppcheck -j"$(nproc)" --cppcheck-build-dir="${REPORT_DIR}/cppcheck" --project="${BUILD_DIR}/compile_commands.json" \
   ${EXTRA_LIBS} \
   -ilib \
   --suppress=*:*lib/* \
   --enable=all --suppress=missingIncludeSystem --inconclusive --inline-suppr \
   --checkers-report="${REPORT_DIR}/checkers-report.txt" \
   --xml --xml-version=2 2> "${DIST_DIR}/cppcheck-result.xml"
if [ $? -ne 0 ]; then
   exit 1;
fi

if command -v cppcheck-htmlreport >/dev/null 2>&1 ; then
   cppcheck-htmlreport \
      --title="libmcp2221a_hid" \
      --file="${DIST_DIR}/cppcheck-result.xml" \
      --checkers-report-file="${REPORT_DIR}/checkers-report.txt" \
      --report-dir="${REPORT_DIR}" \
      --source-dir="${ROOT_DIR}"
   if [ $? -ne 0 ]; then
      exit 1;
   fi
   echo "Cppcheck HTML report written to: ${REPORT_DIR}/index.html"
else
   echo "[WARN] cppcheck-htmlreport not found in PATH; skipping HTML report" >&2
fi

if command -v python3 >/dev/null 2>&1 && [ -f "${ROOT_DIR}/tools/CppcheckSummary.py" ] ; then
   python3 "${ROOT_DIR}/tools/CppcheckSummary.py" \
      --xml "${DIST_DIR}/cppcheck-result.xml" \
      --root "${ROOT_DIR}" \
      --artifact-name "libmcp2221a_hid-${BUILD_TARGET:-linux}-cppcheck" || exit 1
fi
