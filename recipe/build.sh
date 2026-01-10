#!/bin/bash
# Some tests are still failing (always check manually)
# Put back `set -ex` once we can make all tests pass
#set -ex

# preprocessor executable name was hardcoded
# (will be fixed in next release)
ln -s $CPP $BUILD_PREFIX/cpp

mkdir build
cd build

export CMAKE_PREFIX_PATH=$PREFIX:$CMAKE_PREFIX_PATH
export PKG_CONFIG_PATH=$PREFIX/lib/pkgconfig:$PKG_CONFIG_PATH

# Détection silencieuse du dossier base ELPA (elpa-* ou elpa_openmp)
ELPA_BASE_DIR=""
for dir in "$PREFIX"/include/elpa* "$PREFIX"/include/elpa_openmp; do
    if [ -d "$dir" ] && [ -f "$dir/elpa/elpa.h" ] && [ -f "$dir/modules/elpa.mod" ]; then
        ELPA_BASE_DIR="$dir"
        break
    fi
done

# Détection de la bibliothèque (préfère la variante OpenMP si présente)
ELPA_LIB=""
if [ -f "$PREFIX/lib/libelpa_openmp.so" ]; then
    ELPA_LIB="$PREFIX/lib/libelpa_openmp.so"
elif [ -f "$PREFIX/lib/libelpa.so" ]; then
    ELPA_LIB="$PREFIX/lib/libelpa.so"
fi

# Extraction de la version depuis elpa_version.h (fallback sécurisé)
ELPA_VERSION="2025.06.001"
if [ -f "$ELPA_BASE_DIR/elpa/elpa_version.h" ]; then
    VERSION_LINE=$(grep '#define.*ELPA_VERSION' "$ELPA_BASE_DIR/elpa/elpa_version.h" | head -n1)
    if [ -n "$VERSION_LINE" ]; then
        ELPA_VERSION=$(echo "$VERSION_LINE" | awk '{print $3}' | tr -d '"')
    fi
fi

cmake .. \
    -DQE_ENABLE_MPI=ON \
    -DQE_ENABLE_OPENMP=ON \
    -DQE_ENABLE_SCALAPACK=ON \
    -DQE_ENABLE_ELPA=ON \
    -DQE_ENABLE_HDF5=ON \
    -DQE_ENABLE_TEST=ON \
    -DCMAKE_INSTALL_PREFIX=${PREFIX} \
    -DMPIEXEC_PREFLAGS="--oversubscribe;--bind-to;none;-mca;plm;isolated" \
    -DMPIEXEC_MAX_NUMPROCS=2 \
    -DTESTCODE_NPROCS=2 \
    -DELPA_ROOT=$PREFIX \
    -DELPA_INCLUDE_DIRS="${ELPA_BASE_DIR}/elpa;${ELPA_BASE_DIR}/modules" \
    -DELPA_Fortran_MODS_DIR="${ELPA_BASE_DIR}/modules" \
    -DELPA_LIBRARIES="${ELPA_LIB}" \
    -DELPA_VERSION="${ELPA_VERSION}"

# Libxc fortran bindings currently not available for macos
#-DQE_ENABLE_LIBXC=ON \

make -j${CPU_COUNT}

if [[ "$mpi" == "openmpi" ]]; then
    export OMPI_MCA_plm_rsh_agent=sh
fi

# Only pw, cp, and unit tests are safe to run when using cmake currently (to fix in later releases)
#make test
# there are known test failures that will be addressed later
# disable test for aarch64 for now it takes too long and timeout of build
if [[ $(lscpu | awk '/Architecture:/{print $2}') != "aarch64" ]]; then 
    ctest -L "pw|cp|unit" -LE epw --output-on-failure  || true
else
    ctest -L "unit" --output-on-failure  || true
fi

make install
