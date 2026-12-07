// Fuzzes the editor's preferences file (<XDG_CONFIG_HOME>/htd/pyrite64/preferences.json):
// Editor::Preferences::load() (src/editor/preferences.cpp, called by main() at startup), which parses
// it and runs Editor::Input::Keymap::deserialize on the stored keymap, then save(), which serializes
// everything back to the same file. Utils::Proc::getAppDataPath() (src/utils/proc.cpp, built against
// the vendored SDL3) resolves the directory from XDG_CONFIG_HOME, which the harness points at its
// private scratch directory.
#include <cstdint>
#include <string>
#include "app.h"
#include "common.h"
#include "imgui.h"
#include "editor/preferences.h"
#include "utils/proc.h"
#include "json.hpp"

extern "C" int LLVMFuzzerInitialize(int *, char ***) {
  appInit();
  ImGui::CreateContext();  // key and chord names resolve through Dear ImGui's key table
  setenv("XDG_CONFIG_HOME", scratchDir().c_str(), 1);
  return 0;
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
  // Utils::JSON::loadFile returns {} for an empty file and otherwise calls the throwing
  // nlohmann::json::parse, which (by nlohmann's contract) throws parse_error for any text that is not
  // valid JSON; main() does not catch it, so a syntactically broken preferences.json aborts the editor
  // at that one spot (recorded in mayhem/keymap/known-findings/invalid-json/). With it in the loop
  // libFuzzer cannot get past its first mutation, so only non-empty text json::accept() rejects is
  // skipped; everything that parses (wrong types, bad key names, ...) runs through load() uncaught.
  if (size && !nlohmann::json::accept(std::string((const char *)data, size))) return -1;
  auto prefsPath = Utils::Proc::getAppDataPath() / "preferences.json";
  FILE *f = fopen(prefsPath.c_str(), "wb");
  if (!f) abort();
  if (size && fwrite(data, 1, size, f) != size) abort();
  fclose(f);
  Editor::Preferences prefs{};
  prefs.load();
  prefs.save();
  return 0;
}
