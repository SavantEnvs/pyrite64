// Fuzzes pyrite64's PNG -> BCI texture converter (src/build/tools/bci.cpp), run by the project build
// on every BCI-format texture asset: lodepng decode + pyrite64's block encoder.
#include <cstdint>
#include <string>
#include "build/tools/bci.h"
#include "common.h"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
  std::string in = writeScratch("input.png", data, size);
  std::string out = scratchDir() + "/output.bci";
  (void)Build::BCI::convertPNG(in, out);
  return 0;
}
