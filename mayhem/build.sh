#!/usr/bin/env bash
#
# mayhem/build.sh — pyrite64 fuzz harnesses + upstream's doctest unit tests.
#
# Upstream's CMakeLists.txt builds one monolithic SDL3/ImGui GUI executable (and hard-fails without the
# Git LFS font), so this builds the same thing as a library instead: every source of upstream's
# `add_executable(pyrite64 ...)` list except src/main.cpp (which only holds main(), the `ctx` global and
# fatal(); mayhem/harnesses/app.h defines the last two the same way) is compiled instrumented into
# mayhem/build/lib/libpyrite64.a. Its third-party dependencies come from the git submodules, as in
# upstream's CMake (add_subdirectory), built uninstrumented with -g -gdwarf-3: SDL3 (console build, no
# window system: the harnesses never open a window) and SDL3_image (stb backend), with CMake, and
# quickjs-ng's four library sources. CI checks the submodules out with `submodules: true`.
# The unit tests are upstream's own `pyrite64_tests` source list (CMakeLists.txt, PYRITE64_BUILD_TESTS),
# built with normal flags. Everything lands in mayhem/build/ (gitignored), so a re-run or a
# `git clean -ffdX`-ed tree rebuilds it.
set -euo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH

: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${MAYHEM_JOBS:=$(nproc)}"
: "${COVERAGE_FLAGS=}"
: "${SRC:=/mayhem}"
cd "$SRC"

for d in vendored/glm/glm vendored/tiny3d/tools vendored/imgui vendored/SHA256/include vendored/doctest/doctest \
         vendored/SDL/include vendored/SDL_image/include vendored/quickjs-ng/quickjs.c vendored/libdragon/include \
         vendored/ImGuizmo/src vendored/tiny-regex-c/re.c; do
  [ -e "$d" ] || { echo "missing git submodule content: $d (check out with submodules)" >&2; exit 1; }
done

OUT="$SRC/mayhem/build"
DEPS="$OUT/deps"
mkdir -p "$OUT/obj" "$OUT/test-obj" "$OUT/lib" "$DEPS"

# 0) Third-party libraries from the submodules, uninstrumented (-g -gdwarf-3 so backtraces show their
#    source). SDL3 is a console build: no X11/Wayland/GL/Vulkan/audio, since the harnesses never open a
#    window or device (ctx.window and ctx.gpu stay null, as in the CLI).
DEP_CFLAGS="-O2 -g -gdwarf-3"
cmake -S vendored/SDL -B "$DEPS/sdl-build" -G Ninja -DCMAKE_BUILD_TYPE=RelWithDebInfo \
  -DCMAKE_C_FLAGS_RELWITHDEBINFO="$DEP_CFLAGS" -DCMAKE_INSTALL_PREFIX="$DEPS/prefix" \
  -DSDL_UNIX_CONSOLE_BUILD=ON -DSDL_SHARED=OFF -DSDL_STATIC=ON -DSDL_TEST_LIBRARY=OFF -DSDL_TESTS=OFF \
  -DSDL_EXAMPLES=OFF -DSDL_AUDIO=OFF -DSDL_X11=OFF -DSDL_WAYLAND=OFF -DSDL_OPENGL=OFF -DSDL_OPENGLES=OFF \
  -DSDL_VULKAN=OFF -DSDL_KMSDRM=OFF -DSDL_PIPEWIRE=OFF -DSDL_PULSEAUDIO=OFF -DSDL_ALSA=OFF -DSDL_JACK=OFF \
  -DSDL_SNDIO=OFF -DSDL_DBUS=OFF -DSDL_IBUS=OFF -DSDL_HIDAPI=OFF -DSDL_CAMERA=OFF -DSDL_DIALOG=OFF \
  -DSDL_LIBUDEV=OFF >/dev/null
cmake --build "$DEPS/sdl-build" -j "$MAYHEM_JOBS" >/dev/null
cmake --install "$DEPS/sdl-build" >/dev/null
cmake -S vendored/SDL_image -B "$DEPS/sdl_image-build" -G Ninja -DCMAKE_BUILD_TYPE=RelWithDebInfo \
  -DCMAKE_C_FLAGS_RELWITHDEBINFO="$DEP_CFLAGS" -DCMAKE_INSTALL_PREFIX="$DEPS/prefix" \
  -DSDL3_DIR="$DEPS/prefix/lib/cmake/SDL3" -DBUILD_SHARED_LIBS=OFF -DSDLIMAGE_VENDORED=OFF \
  -DSDLIMAGE_DEPS_SHARED=OFF -DSDLIMAGE_SAMPLES=OFF -DSDLIMAGE_AVIF=OFF -DSDLIMAGE_JXL=OFF -DSDLIMAGE_TIF=OFF \
  -DSDLIMAGE_WEBP=OFF -DSDLIMAGE_PNG_LIBPNG=OFF -DSDLIMAGE_JPG_LIBJPEG=OFF >/dev/null
cmake --build "$DEPS/sdl_image-build" -j "$MAYHEM_JOBS" >/dev/null
cmake --install "$DEPS/sdl_image-build" >/dev/null
# quickjs-ng: upstream links its `qjs` library target (QJS_BUILD_LIBC OFF): these four sources, _GNU_SOURCE.
QJS_SRC=(vendored/quickjs-ng/dtoa.c vendored/quickjs-ng/libregexp.c vendored/quickjs-ng/libunicode.c vendored/quickjs-ng/quickjs.c)
mkdir -p "$DEPS/qjs"
compile_qjs() { printf '%s\n' "${QJS_SRC[@]}" | xargs -P "$MAYHEM_JOBS" -I{} sh -c '"$CC" -c "{}" -o "$0/$(basename "{}" .c).o" -O2 -g -gdwarf-3 -D_GNU_SOURCE' "$DEPS/qjs"; }
compile_qjs
DEP_LIBS=("$DEPS"/qjs/*.o "$DEPS/prefix/lib/libSDL3_image.a" "$DEPS/prefix/lib/libSDL3.a" -lpthread -ldl -lm)

T3D=vendored/tiny3d/tools/gltf_importer/src
# Upstream's include dirs and compile definitions (CMakeLists.txt target_include_directories /
# target_compile_definitions of pyrite64), plus the SDL3 prefix and the harness dir.
INC=(-Isrc -Ivendored -Ivendored/imgui -Ivendored/IconFontCppHeaders -Ivendored/SHA256/include
  -Ivendored/ImGuiTextSelect -Ivendored/ImViewGuizmo -Ivendored/ImNodeFlow/include -Ivendored/glm
  -Ivendored/ImGuizmo/src -I"$T3D/lib" -Ivendored/libdragon -Ivendored/SDL_shadercross/include
  -Ivendored/quickjs-ng -Isrc/n64 -In64 -I"$DEPS/prefix/include" -Imayhem/harnesses)
DEFS=(-DIMGUI_USE_WCHAR32 -DIMGUI_DEFINE_MATH_OPERATORS -DGLM_FORCE_QUAT_DATA_XYZW
  '-DPYRITE_ORG_NAME="htd"' '-DPYRITE_APP_NAME="pyrite64"' '-DPYRITE_GH_USER="HailToDodongo"'
  '-DPYRITE_GH_REPO="pyrite64"' '-DPYRITE_DOCS_URL="https://hailtododongo.github.io/pyrite64/docs"'
  "-DPYRITE_VERSION=\"$(sed -n 's/^project(pyrite64 VERSION \([0-9.]*\).*/\1/p' CMakeLists.txt)\"")
CXXSTD=(-std=c++23 -Wno-narrowing -O1)
FUZZFLAGS=($SANITIZER_FLAGS $DEBUG_FLAGS -fsanitize=fuzzer-no-link)

# compile <objdir> <src> <flags...>  -> prints the object path; runs in the background job pool
objs_for() { local dir=$1; shift; for s in "$@"; do echo "$dir/$(echo "$s" | tr '/' '_').o"; done; }
compile_all() {
  local dir=$1; shift; local -a flags=(); while [ "$1" != "--" ]; do flags+=("$1"); shift; done; shift
  printf '%s\n' "$@" | xargs -P "$MAYHEM_JOBS" -I{} bash -c '
    o="$0/$(echo "{}" | tr / _).o"
    case "{}" in
      *.c) c=(); for a in "$@"; do case "$a" in -std=c++*) ;; *) c+=("$a") ;; esac; done; "$CC" -c "{}" -o "$o" "${c[@]}" ;;
      *) "$CXX" -c "{}" -o "$o" "$@" ;;
    esac' "$dir" "${flags[@]}"
}

# The editor's sources: upstream's add_executable(pyrite64 ...) list, read from CMakeLists.txt so it
# follows upstream, minus src/main.cpp.
mapfile -t APP_SRC < <(awk '/^add_executable\(pyrite64/{f=1} f{print} f&&/^\)/{exit}' CMakeLists.txt \
  | grep -oE '[A-Za-z0-9_./-]+\.(cpp|c)\b' | grep -v '^src/main\.cpp$' | sort -u)
[ "${#APP_SRC[@]}" -gt 100 ] || { echo "could not read the pyrite64 source list from CMakeLists.txt" >&2; exit 1; }

CODEPARSER_SRC=(src/utils/codeParser.cpp src/utils/logger.cpp)
BCI_SRC=(src/build/tools/bci.cpp "$T3D/lib/lodepng.cpp")
# cgltf's implementation lives in tiny3d's parser.cpp (CGLTF_IMPLEMENTATION), so the importer is linked as in upstream's binary.
GLTF_SRC=(src/build/autoScale.cpp "$T3D/lib/lodepng.cpp"
  "$T3D/parser.cpp" "$T3D/parser/materialParser.cpp" "$T3D/parser/boneParser.cpp" "$T3D/parser/nodeParser.cpp"
  "$T3D/parser/animParser.cpp" "$T3D/optimizer/meshOptimizer.cpp" "$T3D/optimizer/meshBVH.cpp"
  "$T3D/converter/meshConverter.cpp" "$T3D/converter/animConverter.cpp"
  "$T3D/lib/meshopt/allocator.cpp" "$T3D/lib/meshopt/indexcodec.cpp" "$T3D/lib/meshopt/indexgenerator.cpp"
  "$T3D/lib/meshopt/simplifier.cpp" "$T3D/lib/meshopt/stripifier.cpp" "$T3D/lib/meshopt/spatialorder.cpp"
  "$T3D/lib/meshopt/vcacheanalyzer.cpp" "$T3D/lib/meshopt/vcacheoptimizer.cpp"
  "$T3D/lib/tristrip/connectivity_graph.cpp" "$T3D/lib/tristrip/policy.cpp" "$T3D/lib/tristrip/tri_stripper.cpp")

# 1) The project sources, instrumented (ASan+UBSan, SanCov, DWARF 3); the editor ones also as a library.
ALL_SRC=($(printf "%s\n" "${APP_SRC[@]}" "${CODEPARSER_SRC[@]}" "${BCI_SRC[@]}" "${GLTF_SRC[@]}" | sort -u))
compile_all "$OUT/obj" "${CXXSTD[@]}" "${DEFS[@]}" "${INC[@]}" "${FUZZFLAGS[@]}" -- "${ALL_SRC[@]}"
mapfile -t APP_OBJS < <(objs_for "$OUT/obj" "${APP_SRC[@]}")
rm -f "$OUT/lib/libpyrite64.a"
llvm-ar rcs "$OUT/lib/libpyrite64.a" "${APP_OBJS[@]}"
compile_all "$OUT/obj" $SANITIZER_FLAGS $DEBUG_FLAGS -- mayhem/lsan_off.cc
"$CC" $SANITIZER_FLAGS $DEBUG_FLAGS -c "$STANDALONE_FUZZ_MAIN" -o "$OUT/obj/standalone_main.o"
LSAN_OFF="$OUT/obj/mayhem_lsan_off.cc.o"

# 2) Each harness twice: libFuzzer binary + standalone reproducer.
link_harness() {
  local name=$1; shift
  local -a objs; mapfile -t objs < <(objs_for "$OUT/obj" "$@")
  "$CXX" "${CXXSTD[@]}" "${DEFS[@]}" "${INC[@]}" $SANITIZER_FLAGS $DEBUG_FLAGS $LIB_FUZZING_ENGINE \
    "mayhem/harnesses/$name.cpp" "${objs[@]}" "$LSAN_OFF" -o "$OUT/$name"
  "$CXX" "${CXXSTD[@]}" "${DEFS[@]}" "${INC[@]}" $SANITIZER_FLAGS $DEBUG_FLAGS \
    "mayhem/harnesses/$name.cpp" "${objs[@]}" "$LSAN_OFF" "$OUT/obj/standalone_main.o" -o "$OUT/$name-standalone"
}
# Harnesses over the editor's own objects (Scene, Prefab, Graph, Preferences): the whole library.
link_app_harness() {
  local name=$1
  "$CXX" "${CXXSTD[@]}" "${DEFS[@]}" "${INC[@]}" $SANITIZER_FLAGS $DEBUG_FLAGS $LIB_FUZZING_ENGINE \
    "mayhem/harnesses/$name.cpp" "$OUT/lib/libpyrite64.a" "${DEP_LIBS[@]}" "$LSAN_OFF" -o "$OUT/$name"
  "$CXX" "${CXXSTD[@]}" "${DEFS[@]}" "${INC[@]}" $SANITIZER_FLAGS $DEBUG_FLAGS \
    "mayhem/harnesses/$name.cpp" "$OUT/lib/libpyrite64.a" "${DEP_LIBS[@]}" "$LSAN_OFF" "$OUT/obj/standalone_main.o" \
    -o "$OUT/$name-standalone"
}
link_harness fuzz_codeparser "${CODEPARSER_SRC[@]}" &
link_harness fuzz_bci "${BCI_SRC[@]}" &
link_harness fuzz_gltf "${GLTF_SRC[@]}" &
for h in fuzz_keymap fuzz_scene fuzz_prefab fuzz_graph; do link_app_harness "$h" & done
for j in $(jobs -p); do wait "$j"; done
for h in fuzz_codeparser fuzz_bci fuzz_gltf fuzz_keymap fuzz_scene fuzz_prefab fuzz_graph; do
  [ -x "$OUT/$h" ] && [ -x "$OUT/$h-standalone" ] || { echo "link failed: $h" >&2; exit 1; }
done

# 3) Upstream's unit tests (doctest), NORMAL flags, exactly upstream's pyrite64_tests sources.
TEST_SRC=(tests/main.cpp tests/codeParser.cpp tests/layer.cpp src/utils/codeParser.cpp src/utils/logger.cpp)
compile_all "$OUT/test-obj" -std=c++23 -O1 $COVERAGE_FLAGS -Isrc -Ivendored/doctest -Ivendored/glm -Ivendored/SHA256/include -- "${TEST_SRC[@]}"
mapfile -t TEST_OBJS < <(objs_for "$OUT/test-obj" "${TEST_SRC[@]}")
"$CXX" -std=c++23 $COVERAGE_FLAGS "${TEST_OBJS[@]}" -o "$OUT/pyrite64_tests"

ls -l "$OUT"/fuzz_* "$OUT/pyrite64_tests"
