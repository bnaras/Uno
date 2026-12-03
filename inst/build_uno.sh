#!/bin/bash
#
# build_uno.sh — Build the Uno static library (libuno.a) from source via CMake.
#
# Called by ./configure during R CMD INSTALL. Produces src/unolib/ with
# include/ (the C API headers under include/uno/) and lib/libuno.a.
#
# Modeled on inst/build_highs.sh (highs R package) and inst/build_scip.sh
# (scip R package). The Uno C++ source is vendored as a git submodule at
# inst/uno. Nothing else is bundled: HiGHS (QP/LP subproblems) and MUMPS
# (interior-point KKT systems) are compiled against the headers the 'highs'
# and 'rmumps' packages install and reached at run time through the
# C-callables those packages register (HIGHS_OPTS / MUMPS_OPTS below).
#
# NOTE: do not use `set -e` here. The `which cmake4 || which cmake` fallback
# pattern assigns a failing command substitution inside an if-branch, which
# `set -e` treats as a fatal error. Critical steps below use explicit `|| exit 1`.

#
# Detect tools
#
if test -z "${MAKE}"; then MAKE=`which make 2>/dev/null`; fi
if test -z "${MAKE}"; then MAKE=`which /Applications/Xcode.app/Contents/Developer/usr/bin/make 2>/dev/null`; fi

if test -z "${CMAKE_EXE}"; then CMAKE_EXE=`which cmake4 2>/dev/null`; fi
if test -z "${CMAKE_EXE}"; then CMAKE_EXE=`which cmake3 2>/dev/null`; fi
if test -z "${CMAKE_EXE}"; then CMAKE_EXE=`which cmake 2>/dev/null`; fi
if test -z "${CMAKE_EXE}"; then CMAKE_EXE=`which /Applications/CMake.app/Contents/bin/cmake 2>/dev/null`; fi

if test -z "${CMAKE_EXE}"; then
    echo "Could not find 'cmake'!"
    exit 1
fi

: ${R_HOME=`R RHOME`}
if test -z "${R_HOME}"; then
    echo "'R_HOME' could not be found!"
    exit 1
fi

#
# Compiler settings from R (so the static archive's ABI matches the R session
# that will dlopen the package .so)
#
# Use R's toolchain throughout: R's compiler AND R's flags. CMake reads
# CFLAGS/CXXFLAGS/LDFLAGS from the environment at first configure.
# R's CPPFLAGS is folded into C/CXX flags (CMake has no CPPFLAGS concept).
# No Fortran compiler is exported: the Uno build below is configured with
# FORTRAN_MANGLING_UNDERSCORE, so CMake never probes one (see CMAKE_OPTS).
CFLAGS=`"${R_HOME}/bin/R" CMD config CFLAGS`
CXXFLAGS=`"${R_HOME}/bin/R" CMD config CXXFLAGS`
CPPFLAGS=`"${R_HOME}/bin/R" CMD config CPPFLAGS`
export CC=`"${R_HOME}/bin/R" CMD config CC`
export CXX=`"${R_HOME}/bin/R" CMD config CXX17`
export CFLAGS="${CFLAGS} ${CPPFLAGS}"
export CXXFLAGS="${CXXFLAGS} ${CPPFLAGS}"
export LDFLAGS=`"${R_HOME}/bin/R" CMD config LDFLAGS`

# R-package console-I/O redirection (same idea as the highs package's HIGHS_R_PRINT).
# uno/tools/r_io.h (#ifdef UNO_R_PRINT, pulled in via Logger.hpp and the few
# files using std::cout) routes std::cout/std::cerr to R's console through a
# streambuf over Rprintf/REprintf, so the std::cout symbol never appears in
# libuno.a (needed for R CMD check "checking compiled code").  The R header
# include path comes from R.home("include") (== R_INCLUDE_DIR), always present and
# correct on every platform (Debian/Ubuntu and r-universe put the headers in e.g.
# /usr/share/R/include, NOT ${R_HOME}/include).  Do NOT use `R CMD config --cppflags`:
# that is the "compile against the R library" (embedding) query and returns nothing
# -- "R was not built as a library" -- on an R built without --enable-R-shlib (CRAN's
# fedora-gcc/clang and musl machines), which misses <R_ext/Print.h>/<R_ext/Error.h>.
# Uno's C++ uses no C printf or C `stdout` token, so no funopen/fopencookie FILE*
# redirect is needed and the fix is identically clean on macOS, Linux and Windows.
R_INCLUDE_DIR=`"${R_HOME}/bin/Rscript" -e 'cat(R.home("include"))'`
R_HDR_FLAGS="-I${R_INCLUDE_DIR}"
UNO_RIO_FLAGS="-DUNO_R_PRINT ${R_HDR_FLAGS}"
export CFLAGS="${CFLAGS} ${UNO_RIO_FLAGS}"
export CXXFLAGS="${CXXFLAGS} ${UNO_RIO_FLAGS}"

R_UNO_PKG_HOME=`pwd`
UNO_SRC_DIR=${R_UNO_PKG_HOME}/inst/uno             # Uno C++ source (git submodule)
UNO_BUILD_DIR=${R_UNO_PKG_HOME}/uno_build
UNO_INSTALL_DIR=${R_UNO_PKG_HOME}/src/unolib

echo ""
echo "CMAKE VERSION:  '`${CMAKE_EXE} --version | head -n 1`'"
echo "CC:             '${CC}'"
echo "CXX:            '${CXX}'"
echo "UNO_SRC_DIR:    '${UNO_SRC_DIR}'"
echo "UNO_BUILD_DIR:  '${UNO_BUILD_DIR}'"
echo "UNO_INSTALL_DIR:'${UNO_INSTALL_DIR}'"
echo ""

if test ! -f "${UNO_SRC_DIR}/CMakeLists.txt"; then
    echo "Uno source not found at '${UNO_SRC_DIR}'."
    echo "Initialize the submodule: git submodule update --init inst/uno"
    exit 1
fi

#
# Detect ccache for faster rebuilds (SCIP/HiGHS-style)
#
CCACHE_OPTS=""
CCACHE_EXE=`which ccache 2>/dev/null`
if test -n "${CCACHE_EXE}"; then
    CCACHE_OPTS="-DCMAKE_C_COMPILER_LAUNCHER=${CCACHE_EXE} -DCMAKE_CXX_COMPILER_LAUNCHER=${CCACHE_EXE}"
    echo "Found ccache: ${CCACHE_EXE}"
fi

#
# Optional HiGHS via the R 'highs' package: if HIGHS_R_INCLUDE_DIRS is exported
# (by ./configure, pointing at the directory of highs' highs_ccallable.h),
# enable Uno's HiGHS QP/LP solver in HEADER-ONLY mode -- compile the backend
# against the C API names that header provides and link NO HiGHS library.
# Each entry point is bound at run time through R_GetCCallable (see the
# HIGHS_VIA_R branch of Uno's CMakeLists.txt and HiGHSCApi.hpp).
#
HIGHS_OPTS=""
if test -n "${HIGHS_R_INCLUDE_DIRS}"; then
    HIGHS_OPTS="-DHIGHS_VIA_R:bool=ON -DHIGHS_R_INCLUDE_DIRS=${HIGHS_R_INCLUDE_DIRS}"
    echo "HiGHS (highs package headers): ${HIGHS_R_INCLUDE_DIRS}"
fi

#
# Optional MUMPS via rmumps: if MUMPS_R_INCLUDE_DIRS is exported (by ./configure,
# pointing at the directory of rmumps' dmumps_c.h), enable Uno's MUMPS linear
# solver in HEADER-ONLY mode -- compile MUMPSSolver.cpp against rmumps' headers
# and link NO MUMPS/METIS/MPI/OpenMP library. dmumps_c is bound at load time to
# the C-callables rmumps registers (see src/dmumps_shim.c).
#
MUMPS_OPTS=""
if test -n "${MUMPS_R_INCLUDE_DIRS}"; then
    MUMPS_OPTS="-DMUMPS_VIA_R:bool=ON -DMUMPS_R_INCLUDE_DIRS=${MUMPS_R_INCLUDE_DIRS}"
    echo "MUMPS (rmumps headers): ${MUMPS_R_INCLUDE_DIRS}"
fi

#
# Configure + build the static library
#
mkdir -p "${UNO_BUILD_DIR}"
cd "${UNO_BUILD_DIR}"

# BLAS/LAPACK: Uno's CMake insists on locating them (find_package REQUIRED)
# unless BLAS_LIBRARIES / LAPACK_LIBRARIES are given. The static archive built
# here links nothing; the BLAS/LAPACK externals are resolved by Makevars
# against R's $(BLAS_LIBS) $(LAPACK_LIBS). So hand CMake R's own -l entries
# (the -L directories are not needed for an archive) and skip the discovery,
# which is fragile: without a Fortran compiler enabled, FindBLAS cannot link
# Rtools' static OpenBLAS on Windows and the configure stops.
r_link_names() {
    # keep "-lname" tokens and absolute library paths; join with ';' for CMake
    out=""
    for tok in "$@"; do
        case "${tok}" in
            -l*|/*) out="${out}${out:+;}${tok}" ;;
        esac
    done
    echo "${out}"
}
UNO_BLAS_LIBRARIES=`r_link_names \`"${R_HOME}/bin/R" CMD config BLAS_LIBS\``
UNO_LAPACK_LIBRARIES=`r_link_names \`"${R_HOME}/bin/R" CMD config LAPACK_LIBS\``
# an R without explicit flags (external BLAS resolved by the linker): any
# non-empty value disables the discovery, and nothing is linked here anyway.
test -n "${UNO_BLAS_LIBRARIES}"   || UNO_BLAS_LIBRARIES="-lblas"
test -n "${UNO_LAPACK_LIBRARIES}" || UNO_LAPACK_LIBRARIES="-llapack"
echo "BLAS_LIBRARIES (to Uno's CMake):   '${UNO_BLAS_LIBRARIES}'"
echo "LAPACK_LIBRARIES (to Uno's CMake): '${UNO_LAPACK_LIBRARIES}'"

# USE_OPENMP: ON by default since Uno 2.7.5. Uno's own sources use no OpenMP;
# the option only adds find_package(OpenMP REQUIRED) for a system MUMPS or a
# SPRAL, neither of which this build looks for (see below). The R build is
# sequential (no OpenMP in R's toolchain on macOS, and CRAN limits installs to
# two cores), so keep it off.
#
# FORTRAN_MANGLING_UNDERSCORE: Uno's CMake otherwise compiles and links a
# Fortran probe just to learn how BLAS/LAPACK symbols are spelled. Nothing in
# this build is Fortran; the archive's BLAS/LAPACK/Fortran-runtime externals
# are resolved by Makevars against R's $(BLAS_LIBS) $(LAPACK_LIBS) $(FLIBS),
# which use the gfortran convention (lowercase, trailing underscore) on every
# platform R supports. Assuming it keeps the build independent of a working
# Fortran link step (GitHub's macos-26 image of 2026-10 pairs Command Line
# Tools 27's SDK with an older Xcode linker, and gfortran cannot link there).
#
# Optional system libraries: Uno's CMake looks for HSL (MA27/MA57/MA86), BQPD,
# SPRAL, METIS, AMPL, a system HiGHS and a system MUMPS on the build machine and
# compiles the matching backends when it finds them. This package links none of
# them (Makevars links only libuno.a and R's BLAS/LAPACK), so a stray copy on the
# build machine would leave unresolved symbols in the package library. A cache
# value of IGNORE makes find_library skip the search and the if() false.
CMAKE_OPTS="
    -DCMAKE_BUILD_TYPE=Release
    -DBUILD_STATIC_LIBS:bool=ON
    -DBUILD_SHARED_LIBS:bool=OFF
    -DENABLE_TESTS:bool=OFF
    -DUSE_OPENMP:bool=OFF
    -DFORTRAN_MANGLING_UNDERSCORE:bool=ON
    -DHSL=IGNORE -DMA57=IGNORE -DMA27=IGNORE -DMA86=IGNORE -DBQPD=IGNORE
    -DSPRAL=IGNORE -DMETIS=IGNORE -DAMPLSOLVER=IGNORE -DHIGHS=IGNORE
    -DCMAKE_DISABLE_FIND_PACKAGE_MUMPS:bool=ON
    -DBLAS_LIBRARIES=\"${UNO_BLAS_LIBRARIES}\"
    -DLAPACK_LIBRARIES=\"${UNO_LAPACK_LIBRARIES}\"
    -DCMAKE_POSITION_INDEPENDENT_CODE:bool=ON
    -DCMAKE_INSTALL_PREFIX=${UNO_INSTALL_DIR}
    -DCMAKE_VERBOSE_MAKEFILE:bool=ON
    ${CCACHE_OPTS}
    ${HIGHS_OPTS}
    ${MUMPS_OPTS}
"

if test "$(uname -s)" = "Darwin"; then
    CMAKE_PLATFORM_OPTS="-DCMAKE_HOST_APPLE:bool=ON"
else
    # On Windows/Rtools CMake otherwise defaults to an "NMake"/VS generator and
    # fails; force the Rtools make. Harmless on Linux (already the default).
    CMAKE_PLATFORM_OPTS="-G \"Unix Makefiles\""
fi

eval ${CMAKE_EXE} "${UNO_SRC_DIR}" ${CMAKE_OPTS} ${CMAKE_PLATFORM_OPTS} || exit 1

# Default to 2 parallel jobs: CRAN policy asks installs to use at most 2 cores
# (a higher default tripped the "CPU time N times elapsed" install NOTE).
# Developers/CI can raise it via UNO_BUILD_JOBS.
${MAKE} -j"${UNO_BUILD_JOBS:-2}" install || exit 1

cd "${R_UNO_PKG_HOME}"

# Uno's CMake may install into lib/ or lib64/; normalize to lib/ so the
# Makevars `-L${UNO_INSTALL_DIR}/lib -luno` link path is correct on multilib
# distros (Fedora/RHEL put 64-bit static libs in lib64/).
if test ! -f "${UNO_INSTALL_DIR}/lib/libuno.a" && test -f "${UNO_INSTALL_DIR}/lib64/libuno.a"; then
    mkdir -p "${UNO_INSTALL_DIR}/lib"
    cp "${UNO_INSTALL_DIR}/lib64/libuno.a" "${UNO_INSTALL_DIR}/lib/"
fi

if test ! -f "${UNO_INSTALL_DIR}/lib/libuno.a"; then
    echo "Uno static library (libuno.a) was not produced!"
    exit 1
fi

echo ">>> Uno installed to ${UNO_INSTALL_DIR}"
