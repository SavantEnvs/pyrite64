// Fuzzes a project's .prefab file: Project::Prefab::deserialize (src/project/scene/prefab.cpp, the
// object tree and component deserializers), then serialize() as Prefab::save() writes it back.
// The asset manager reads .prefab files with Utils::FS::loadTextFile and passes the text here.
#include <cstdint>
#include <string>
#include "app.h"
#include "common.h"
#include "utils/fs.h"
#include "project/scene/prefab.h"

extern "C" int LLVMFuzzerInitialize(int *, char ***) {
  appInit();
  return 0;
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
  std::string path = writeScratch("input.prefab", data, size);
  Project::Prefab prefab{};
  prefab.deserialize(Utils::FS::loadTextFile(path));
  std::string out = prefab.serialize();
  (void)out;
  return 0;
}
