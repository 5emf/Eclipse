// Node >=18. Extract only the Studio launcher, never package the rest of Eclipse.lua.
import { readFileSync, writeFileSync } from "node:fs"
const read = p => readFileSync(new URL(p,import.meta.url),"utf8").replaceAll("\r\n","\n")
const entry = read("../Eclipse.lua").match(/^-- BEGIN ECLIPSE STUDIO CLIENT$[\s\S]*?^-- END ECLIPSE STUDIO CLIENT$/m)?.[0]
if (!entry || entry.length > 1500 || !entry.includes("require(script.EclipseAccess)")) {
  throw Error("Missing or invalid Studio launcher")
}
function item(name, source, children="", type="ModuleScript") {
  const safe = source.replaceAll("]]>","]]]]><![CDATA[>")
  return '<Item class="'+type+'" referent="RBX'+name+'"><Properties><string name="Name">'+name+
    '</string><ProtectedString name="Source"><![CDATA['+safe+']]></ProtectedString></Properties>'+children+'</Item>'
}
const children = ["Core","Audio","View"].map(k=>item(k,read("EclipseAccess/"+k+".lua"))).join("")
const access = item("EclipseAccess",read("EclipseAccess/init.lua"),children)
const client = item("Eclipse",entry+"\n",access,"LocalScript")
const xml = '<roblox version="4"><External>null</External><External>nil</External>'+client+'</roblox>\n'
writeFileSync(new URL("Eclipse.rbxmx",import.meta.url),xml)
