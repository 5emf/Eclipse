// Run with Node and luau-web 1.4.0 installed locally. No game connection.
import { LuauState } from 'luau-web'
import { readFileSync } from 'node:fs'
const read = p => readFileSync(new URL(p, import.meta.url),'utf8')
const state = await LuauState.createAsync()
try {
  const modules = ['Core','Audio','View','init']
  const source = Object.fromEntries(modules.map(name=>[name,read('../EclipseAccess/'+name+'.lua')]))
  for (const name of modules) state.loadstring(source[name], name, true)
  const wrap = s => '(function()\n'+s+'\nend)()'
  const prefix = 'local Core = '+wrap(source.Core)+'\n'
  console.log(await state.loadstring(prefix+'return '+wrap(read('Core.spec.lua'))+'(Core)', 'Core.spec', true)())
  const smoke = read('Client.spec.lua')
    .replace('-- MODULES',()=>modules.slice(1).map(name=>'modules.'+name+' = '+wrap(source[name])).join('\n'))
  console.log(await state.loadstring(prefix+smoke,'Client.spec',true)())
} finally {
  state.destroy()
}
