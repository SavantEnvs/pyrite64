// Fuzzes the first step of the glTF/GLB model import the editor runs on every model asset of a
// project (AssetManager::reloadEntry, src/project/assetManager.cpp): Build::computeAutoBaseScale()
// (src/build/autoScale.cpp) — cgltf parse + buffer load, pyrite64's own node-transform walk and
// POSITION-accessor bounds scan.
//
// The next step, T3DM::parseGLTF() (vendored tiny3d importer), is NOT called: it passes a NULL
// cgltf_data* to cgltf_validate() whenever cgltf_parse_file() fails (parser.cpp, after the
// file_not_found check), so every malformed input — the empty file included — crashes there and the
// target could not fuzz anything else. The same pattern is in Build::buildCollision
// (src/build/collisionBuilder.cpp). Reproducer: mayhem/gltf/known-findings/parsegltf-null-validate/.
// Add parseGLTF back here once upstream checks the parse result.
#include <cstdint>
#include <string>
#include "build/autoScale.h"
#include "common.h"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
  std::string path = writeScratch("model.glb", data, size);
  (void)Build::computeAutoBaseScale(path);
  return 0;
}
