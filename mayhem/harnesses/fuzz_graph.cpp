// Fuzzes a project's node graph (.p64graph) as the build does it (Build::buildNodeGraphAssets,
// src/build/nodeGraphBuilder.cpp): load the file, Project::Graph::Graph::deserialize, then build() into
// the binary blob and the generated C++ source. Also runs the two static readers the editor uses on
// the same file (getVariables, getObjectRefs).
// Node specs come from the built-in JS definitions in data/nodes (QuickJS), loaded once, as the
// editor does at startup; an ImGui context exists because ImNodeFlow creates its canvas through it.
#include <cstdint>
#include <string>
#include "app.h"
#include "common.h"
#include "imgui.h"
#include "utils/fs.h"
#include "utils/binaryFile.h"
#include "project/graph/graph.h"
#include "project/graph/nodeRegistry.h"

extern "C" int LLVMFuzzerInitialize(int *, char ***) {
  appInit();
  ImGui::CreateContext();
  // No user node dir: a project's <project>/nodes would hold user .js specs, not part of the input.
  Project::Graph::Node::reloadSpecs(scratchDir() + "/nodes");
  return 0;
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
  // Graph::deserialize parses with the throwing nlohmann::json::parse, which (by nlohmann's contract)
  // throws parse_error for any text that is not valid JSON, and nothing in the editor or the build
  // catches it: every syntactically broken .p64graph aborts pyrite64 at that one spot. That crash is
  // recorded (mayhem/graph/known-findings/invalid-json/); with it in the loop libFuzzer cannot get past
  // its first mutation. So only text json::accept() rejects is skipped; everything that parses
  // (wrong types, missing fields, bad ids, ...) runs through deserialize and build() uncaught.
  if (!nlohmann::json::accept(std::string((const char *)data, size))) return -1;
  std::string path = writeScratch("input.p64graph", data, size);
  auto json = Utils::FS::loadTextFile(path);
  (void)Project::Graph::Graph::getVariables(json);
  (void)Project::Graph::Graph::getObjectRefs(json);
  Project::Graph::Graph graph{};
  graph.deserialize(json);
  Utils::BinaryFile binFile{};
  std::string source{};
  graph.build(binFile, source, 0x1234);
  return 0;
}
