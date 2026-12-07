// Fuzzes a project's scene file (data/scenes/<id>/scene.json) the way the editor and the CLI build
// load it: Project::Scene's constructor (src/project/scene/scene.cpp) reads the file and runs
// Scene::deserialize (scene conf, layers, the object tree and every component's deserializer), then
// serialize() writes it back as Scene::save() does.
#include <cstdint>
#include <string>
#include "app.h"
#include "common.h"
#include "project/scene/scene.h"

extern "C" int LLVMFuzzerInitialize(int *, char ***) {
  appInit();
  return 0;
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
  static const std::string proj = [] {
    std::filesystem::create_directories(scratchDir() + "/data/scenes/1");
    return scratchDir();
  }();
  writeScratch("data/scenes/1/scene.json", data, size);
  Project::Scene scene{1, proj};
  std::string out = scene.serialize(false);
  (void)out;
  return 0;
}
