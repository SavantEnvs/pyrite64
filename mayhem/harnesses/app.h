// Shared setup for the harnesses that link the whole editor library (mayhem/build/lib/libpyrite64.a):
// the globals src/main.cpp defines (main.cpp itself is not linked, it has main()), and the editor's
// startup steps that the code under test relies on.
#pragma once
#include <climits>
#include <cstdarg>
#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <unistd.h>
#include "context.h"
#include "editor/pages/editorScene.h"  // complete types for Context's unique_ptr members
#include "renderer/scene.h"
#include "tiny3d/tools/gltf_importer/src/structs.h"
#include "project/component/components.h"

// src/main.cpp:49-56 (same definitions; ctx.project, ctx.window and ctx.gpu stay null as in a headless run).
Context ctx{};
constinit SDL_GPUSampler *texSamplerRepeat{nullptr};
namespace T3DM { thread_local Config config{}; }

// src/main.cpp:130 prints the error, shows a message box and exit(-1)s. Without a display the box is a
// no-op, so abort() instead of exit() to get a real crash report for the same condition.
void fatal(const char *fmt, ...) {
  va_list args;
  va_start(args, fmt);
  vfprintf(stderr, fmt, args);
  va_end(args);
  fputc('\n', stderr);
  abort();
}

// main() does Project::Component::init() and then chdirs to the app resource dir (the one holding
// data/). The harness binaries live in <repo>/mayhem/build/, so the repo root is two levels up.
static void appInit() {
  Project::Component::init();
  char exe[PATH_MAX];
  ssize_t n = readlink("/proc/self/exe", exe, sizeof(exe) - 1);
  if (n <= 0) abort();
  exe[n] = 0;
  std::filesystem::current_path(std::filesystem::path(exe).parent_path().parent_path().parent_path());
}
