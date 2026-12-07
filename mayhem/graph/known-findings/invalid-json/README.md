# Project::Graph::Graph::deserialize: uncaught parse_error on an empty or non-JSON .p64graph

`Graph::deserialize` (src/project/graph/graph.cpp) parses the file with the throwing
`nlohmann::json::parse(jsonData)`, unlike the scene, prefab and the graph's own `getVariables` /
`getObjectRefs`, which pass `allow_exceptions = false`. Nothing up the stack catches it
(`Build::buildNodeGraphAssets`, the node editor, `main`), so an empty, truncated or otherwise invalid
`.p64graph` in a project's `assets/` aborts the editor and the CLI build:

    terminate called after throwing an instance of 'nlohmann::json_abi_v3_12_0::detail::parse_error'
      what():  [json.exception.parse_error.101] parse error at line 2, column 1: syntax error while parsing value - unexpected end of input

It is the same class of bug as upstream fix c2753483a3 (empty keybind file crash). `fuzz_graph` skips
input that `nlohmann::json::accept()` rejects, because with this crash in the loop libFuzzer never gets
past its first mutation; so the standalone binary skips it too. Reproduce it with the editor itself, or
with a 3-line program calling `Project::Graph::Graph{}.deserialize("\n")` linked like fuzz_graph.
`newline.p64graph` is the input.
