# T3DM::parseGLTF: NULL cgltf_data passed to cgltf_validate

Any input `cgltf_parse_file()` rejects (here the empty file; also truncated or non-glTF bytes) leaves
`data == NULL`; `T3DM::parseGLTF` (vendored/tiny3d/tools/gltf_importer/src/parser.cpp) only checks for
`cgltf_result_file_not_found` before calling `cgltf_validate(data)`, which dereferences it:

    cgltf.h:1557:35: runtime error: member access within null pointer of type 'cgltf_data'

The editor reaches it from `Project::AssetManager::reloadEntry` for every `.glb`/`.gltf` in a project's
`assets/`, so a corrupt model file crashes pyrite64. `Build::buildCollision`
(src/build/collisionBuilder.cpp) repeats the pattern.
