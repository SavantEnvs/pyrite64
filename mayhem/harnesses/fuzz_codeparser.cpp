// Fuzzes pyrite64's user-script scanner (src/utils/codeParser.cpp): every C++ script in a project is
// run through parseScriptData() (P64_DATA / P64_DATA_TYPE structs, [[P64::...]] attributes, quoted
// includes) and hasFunction() by the editor and the build; calcStructSize() sizes the result.
#include <cstdint>
#include <filesystem>
#include <string>
#include "utils/codeParser.h"
#include "common.h"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
  std::string src(reinterpret_cast<const char *>(data), size);
  // The script's own path decides where its quoted includes are looked up; nothing is written there.
  std::filesystem::path scriptPath = std::filesystem::path(scratchDir()) / "src" / "user" / "script.cpp";
  auto s = Utils::CPP::parseScriptData(src, scriptPath, {std::filesystem::path(scratchDir()) / "src"});
  (void)Utils::CPP::calcStructSize(s);
  auto d = Utils::CPP::parseDataStruct(src, "Data");
  (void)Utils::CPP::calcStructSize(d);
  (void)Utils::CPP::hasFunction(src, "void", "update");
  (void)Utils::CPP::hasFunction(src, "void", "init");
  return 0;
}
