"""After make_aura_previews.py and trading/catalog.py, pass a control-center checkout."""
import json, re, shutil, sys
from pathlib import Path
root = Path(__file__).resolve().parents[1]
web = Path(sys.argv[1]).resolve()
lib = web / 'src/lib/eclipse'
def read(name):
    return json.loads((root / name).read_text())
p = read('assets/auras/previews_v2.json')
idx = read('assets/vfx/index_v2.json')
trade = read('trading/catalog.json')
files = {'assets/auras/'+s for s in ['previews_v2.json','reaper_v1.png','lightning_charge_pink.png']}
files.add('assets/vfx/index_v2.json')
effects = {}
for name in sorted({item['file'] for item in idx}):
    assert re.fullmatch(r'[a-zA-Z0-9_]+\.json',name)
    files.add('assets/vfx/'+name)
    for fx in read('assets/vfx/'+name)['effects']:
        effects[name,fx['id']] = fx
entries = []
for kind in ['models','builtin','special','rarity','vfx']:
    for a in idx if kind=='vfx' else p[kind]:
        key = ('vfx_' if kind=='vfx' else '')+a['id']
        locked = kind in ('special','rarity') or bool(a.get('ownerOnly'))
        assert trade[key]['owner']==locked and trade[key]['name']==a['name'],key
        row = dict(id=key,name=a['name'],kind='model' if kind=='models' else kind)
        if locked: row['ownerOnly']=True
        elif kind=='models':
            assert trade[key]['odds']==a['odds']
            row['odds']=int(a['odds'])
        else: row['odds']=1000
        if kind=='vfx':
            row['pack']=a['pack']
            if effects[a['file'],a['id']].get('anim'): row['motion']='Keyframes'
        if a.get('clips'): row['motion']='Keyframes'
        if kind=='special': row['motion']='Custom rig'
        entries.append(row)
assert len(entries)==len(set(x['id'] for x in entries))==len(trade)
for f in sorted(files):
    target=web/'public'/f
    target.parent.mkdir(parents=True,exist_ok=True)
    shutil.copyfile(root/f,target)
(lib/'rolls.json').write_text(json.dumps(entries,indent=2,ensure_ascii=False)+'\n')
for f in ('auraview_core.ts','auraview.ts','AuraPreviews.tsx'):
    target=lib/f
    target.write_text(target.read_text().splitlines()[0]+'\n'+(root/'credits/web'/f).read_text())
path=root/'Eclipse.lua'
lua=path.read_text()
start=lua.index('        -- BEGIN OPTIONAL AURAS')
end=lua.index('        -- END OPTIONAL AURAS', start)
lines=['        -- BEGIN OPTIONAL AURAS','        local optional = {']
for row in entries:
    if row['kind'] in ('builtin','vfx') and not row.get('ownerOnly'):
        lines.append('            [%s] = %s,' % tuple(json.dumps(row[k],ensure_ascii=False) for k in ('id','name')))
path.write_text(lua[:start]+'\n'.join(lines)+'\n        }\n'+lua[end:])
