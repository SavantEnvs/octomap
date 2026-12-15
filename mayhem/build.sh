#!/usr/bin/env bash
#
# mayhem/build.sh — build octomap's fuzz targets and its own test suite.
#
#  1. build/fuzz : the octomap/ CMake project (libs + CLI tools) with $SANITIZER_FLAGS,
#                  SanCov (-fsanitize=fuzzer-no-link) and $DEBUG_FLAGS, for the libFuzzer harnesses.
#  1b. build/afl : the same project built with afl-clang-fast(++) + $SANITIZER_FLAGS + $DEBUG_FLAGS,
#                  for the two AFL file-input targets binvox2bt and binvox2bt_unique_offsets
#                  (Mayhemfile `afl: true`; each binary is its own reproducer, no -standalone).
#  2. mayhem/harnesses/*.cpp linked against the sanitized static libs, twice each:
#     libFuzzer binary /mayhem/<name> and run-once reproducer /mayhem/<name>-standalone.
#  3. build/test : the same project with upstream's normal flags and BUILD_TESTING=ON, for
#                  mayhem/test.sh (ctest + golden outputs).
# Build dirs live under build/, which upstream's .gitignore already ignores.
set -euo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH

: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${MAYHEM_JOBS:=$(nproc)}"
: "${COVERAGE_FLAGS=}"
export SANITIZER_FLAGS DEBUG_FLAGS CC CXX LIB_FUZZING_ENGINE MAYHEM_JOBS COVERAGE_FLAGS

cd "$SRC"
FUZZ_FLAGS="$SANITIZER_FLAGS -fsanitize=fuzzer-no-link $DEBUG_FLAGS"

mkdir -p build
$CXX $SANITIZER_FLAGS $DEBUG_FLAGS -c mayhem/lsan_off.cc -o build/lsan_off.o

# 1) sanitized + instrumented project build. Debug, not upstream's default Release:
#    octomap/CMakeModules/CompilerSettings.cmake defines NDEBUG for Release (and CMake's
#    RelWithDebInfo/MinSizeRel do too), which would compile every upstream assert out.
#    CMAKE_CXX_FLAGS_DEBUG is emptied so CMake's own trailing -g can't override $DEBUG_FLAGS.
cmake -S octomap -B build/fuzz -DCMAKE_BUILD_TYPE=Debug -DCMAKE_CXX_FLAGS_DEBUG= -DBUILD_TESTING=OFF \
      -DBUILD_SHARED_LIBS=OFF \
      -DCMAKE_CXX_FLAGS="$FUZZ_FLAGS" \
      -DCMAKE_EXE_LINKER_FLAGS="$SANITIZER_FLAGS $SRC/build/lsan_off.o"
cmake --build build/fuzz -j"$MAYHEM_JOBS" --target octomap octomath

# 1b) the binvox CLIs, AFL-instrumented (the binvox parser lives only in their main()s);
#     Debug for the same reason as 1): keep upstream's asserts
CC=afl-clang-fast CXX=afl-clang-fast++ \
cmake -S octomap -B build/afl -DCMAKE_BUILD_TYPE=Debug -DCMAKE_CXX_FLAGS_DEBUG= -DBUILD_TESTING=OFF \
      -DBUILD_SHARED_LIBS=OFF \
      -DCMAKE_CXX_FLAGS="$SANITIZER_FLAGS $DEBUG_FLAGS" \
      -DCMAKE_EXE_LINKER_FLAGS="$SANITIZER_FLAGS $DEBUG_FLAGS $SRC/build/lsan_off.o"
cmake --build build/afl -j"$MAYHEM_JOBS" --target binvox2bt binvox2bt_unique_offsets
cp build/afl/binvox2bt build/afl/binvox2bt_unique_offsets /mayhem/

# 2) libFuzzer harnesses + standalone reproducers
#    (--whole-archive keeps every tree class's static factory registration for AbstractOcTree::read)
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -c "$STANDALONE_FUZZ_MAIN" -o build/standalone_main.o
LIBS="-Wl,--whole-archive build/fuzz/liboctomap.a -Wl,--no-whole-archive build/fuzz/liboctomath.a"
for h in mayhem/harnesses/*.cpp; do
  n=$(basename "$h" .cpp)
  $CXX $FUZZ_FLAGS -std=c++11 -Ioctomap/include -c "$h" -o "build/$n.o"
  $CXX $SANITIZER_FLAGS $DEBUG_FLAGS $LIB_FUZZING_ENGINE "build/$n.o" build/lsan_off.o $LIBS -o "/mayhem/$n"
  $CXX $SANITIZER_FLAGS $DEBUG_FLAGS "build/$n.o" build/standalone_main.o build/lsan_off.o $LIBS -o "/mayhem/$n-standalone"
done

# 3) test suite with upstream's normal flags (no sanitizers, no -gdwarf-3)
#    (shared libs, as installed: with static libs the tree-type factory loses the
#    registrations of tree classes a tool never names, e.g. compare_octrees on an .ot)
cmake -S octomap -B build/test -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=ON -DBUILD_SHARED_LIBS=ON \
      -DCMAKE_CXX_FLAGS="$COVERAGE_FLAGS" -DCMAKE_EXE_LINKER_FLAGS="$COVERAGE_FLAGS"
cmake --build build/test -j"$MAYHEM_JOBS"
