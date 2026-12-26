// From repository root with luau-web installed, run node tools/test_copy.mjs
import { LuauState } from "luau-web";
import { readFileSync } from "node:fs";
const read = path => readFileSync(path, "utf8");
const main = read("Eclipse.lua");
const version = main.match(/local ENGINE_VERSION = "(\w+)"/)[1];
const engine = read("engine/engine-" + version + ".lua");
const state = await LuauState.createAsync({ print: console.log });
try {
    state.loadstring(main, "main", true);
    state.loadstring(engine, "engine", true);
    const test = read("tools/test_copy.luau").replace(/-- EXTRACT (.+?) TO (.+)/g, (_, a, b) => {
        const start = engine.indexOf(a);
        const end = engine.indexOf(b, start + 1);
        if (start < 0 || end < 0) throw Error(a + ".." + b);
        return engine.slice(start, end);
    });
    await state.loadstring(test, "copy", true)();
} catch (err) {
    console.error(String(err));
    process.exitCode = 1;
} finally {
    state.destroy();
}
