# Editor::Preferences::load: uncaught parse_error on a non-JSON preferences.json

`Editor::Preferences::load()` (src/editor/preferences.cpp:25) reads the file with
`Utils::JSON::loadFile`, which returns `{}` for an empty file but otherwise calls the throwing
`nlohmann::json::parse`. `main()` calls `ctx.prefs.load()` (src/main.cpp:290) with no try/catch, so a
truncated or otherwise invalid preferences.json (for example `truncated.json`, a half-written save)
aborts the editor at startup, every time, until the file is deleted by hand:

    terminate called after throwing an instance of 'nlohmann::json_abi_v3_12_0::detail::parse_error'

`fuzz_keymap` skips non-empty input that `nlohmann::json::accept()` rejects, because with this crash in
the loop libFuzzer never gets past its first mutation. Everything that parses runs through `load()`
and `save()` uncaught, including the `type_error`s from `doc.value(...)` on wrong-typed fields.
