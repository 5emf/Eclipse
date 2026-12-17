// Eclipse control: the "Aura previews" tab. Every aura Eclipse can wear, on a rig, moving.
// Needs: npm i three (0.160+), and auraview.ts + auraview_core.ts next to this file (src/lib/eclipse/).
// <AuraPreviews invoke={(body) => supabase.functions.invoke("eclipse-github", { body }).then(r => { if (r.error) throw r.error; return r.data; })} />
import { useEffect, useMemo, useRef, useState } from "react";
import { createAuraViewer, type AuraViewer } from "./auraview";
import * as C from "./auraview_core";

// where the script itself downloads its assets (SETTINGS.Auras.assetBase in Eclipse.lua): the preview data
// (assets/auras/previews_v2.json, made by tools/make_aura_previews.py) and the VFX packs (assets/vfx) live there
export const ASSET_BASE = "https://raw.githubusercontent.com/5emf/Eclipse/ccr-3b4dfcff-nyfy0w/";
const KINDS: [string, string][] = [["all", "All"], ["special", "Special"], ["model", "Auras"], ["rarity", "Rarity"], ["builtin", "Built-in"], ["vfx", "VFX packs"]];
const KIND_NAME: Record<string, string> = { special: "Special (owner only)", model: "From AURAS.rbxm", rarity: "Rarity aura", builtin: "Built-in", vfx: "VFX pack effect" };
const UI = { bg: "#0b0a0d", panel: "#141318", border: "#2a2830", accent: "#ff7a2f", on: "#9fd3ff", text: "#e9e6ee", dim: "#8d8896" };

/** asks the edge function for Roblox pictures, 30 at a time, each id once */
function pictureLoader(invoke: (body: unknown) => Promise<any>) {
  const cache = new Map<string, Promise<string | null>>();
  let queue: { id: string; done: (v: string | null) => void }[] = [], timer: any = null;
  const flush = async () => {
    timer = null;
    const batch = queue.splice(0, 30);
    if (queue.length) timer = setTimeout(flush, 50);
    try {
      const r = await invoke({ action: "assetImages", ids: batch.map((b) => b.id) });
      for (const b of batch) b.done(r?.images?.[b.id] ?? null);
    } catch { for (const b of batch) b.done(null); }
  };
  return (id: string) => {
    if (!cache.has(id)) cache.set(id, new Promise((done) => { queue.push({ id, done }); timer ||= setTimeout(flush, 80); }));
    return cache.get(id)!;
  };
}

export default function AuraPreviews({ rules, invoke }: { rules?: Record<string, { enabled: boolean; odds?: number }>; invoke: (body: unknown) => Promise<any> }) {
  const [list, setList] = useState<C.CatalogEntry[] | null>(null);
  const [error, setError] = useState("");
  const [query, setQuery] = useState(""), [kind, setKind] = useState("all");
  const [sel, setSel] = useState<C.CatalogEntry | null>(null);
  const [rig, setRig] = useState<"Original" | "R6" | "R15">("Original"), [walk, setWalk] = useState(false), [color, setColor] = useState("#ff7a2f");
  const [thumbs, setThumbs] = useState<Record<string, string>>({});
  const [stats, setStats] = useState({ particles: 0, prims: 0, missingTextures: 0 });
  const viewHost = useRef<HTMLDivElement>(null), thumbHost = useRef<HTMLDivElement>(null);
  const viewer = useRef<AuraViewer | null>(null), thumbViewer = useRef<AuraViewer | null>(null);
  const textureUrl = useMemo(() => pictureLoader(invoke), [invoke]);

  useEffect(() => {
    Promise.all([fetch(ASSET_BASE + "assets/auras/previews_v2.json").then(async (r) => {
      if (r.status === 404) r = await fetch(ASSET_BASE + "assets/auras/previews_v1.json");
      if (!r.ok) throw new Error("Catalogue unavailable");
      return r.json();
    }), fetch(ASSET_BASE + "assets/vfx/index_v2.json").then((r) => r.json())])
      .then(([prev, idx]) => { const l = C.catalog(prev, idx); setList(l); setSel(l[0]); })
      .catch((e) => setError("Could not load the aura data: " + e));
  }, []);
  useEffect(() => {
    if (!viewHost.current || !thumbHost.current) return;
    viewer.current = createAuraViewer(viewHost.current, { assetBase: ASSET_BASE, textureUrl });
    thumbViewer.current = createAuraViewer(thumbHost.current, { assetBase: ASSET_BASE, textureUrl, still: true });
    const id = setInterval(() => viewer.current && setStats({ ...viewer.current.info }), 500);
    return () => { clearInterval(id); viewer.current?.dispose(); thumbViewer.current?.dispose(); };
  }, [textureUrl]);
  useEffect(() => { if (sel) viewer.current?.show(sel); }, [sel]);
  useEffect(() => { viewer.current?.setRig(rig); }, [rig]);
  useEffect(() => { viewer.current?.setWalk(walk); }, [walk]);
  useEffect(() => { const h = color.replace("#", ""); viewer.current?.setColor([parseInt(h.slice(0, 2), 16), parseInt(h.slice(2, 4), 16), parseInt(h.slice(4, 6), 16)]); }, [color]);

  const shown = useMemo(() => (list ? C.filterCatalog(list, query, kind) : []), [list, query, kind]);
  const [page, setPage] = useState(0);
  useEffect(() => setPage(0), [query, kind]);
  const PER = 48, pages = Math.max(1, Math.ceil(shown.length / PER)), slice = shown.slice(page * PER, page * PER + PER);
  // gallery pictures for the tiles on this page, one at a time (each runs the aura 2 s off screen)
  useEffect(() => {
    let stop = false;
    (async () => {
      for (const e of slice) {
        if (stop || thumbs[e.id] || !thumbViewer.current) continue;
        const url = await thumbViewer.current.snapshot(e, 192, 144, 2).catch(() => "");
        if (!stop && url) setThumbs((t) => ({ ...t, [e.id]: url }));
        await new Promise((r) => setTimeout(r, 30));
      }
    })();
    return () => { stop = true; };
  }, [page, shown]); // eslint-disable-line react-hooks/exhaustive-deps

  const rule = sel?.kind === "model" ? rules?.[sel.id] : undefined;
  const odds = rule?.odds ?? sel?.odds;
  const chip = (on: boolean) => ({ padding: "4px 10px", borderRadius: 999, border: `1px solid ${on ? UI.accent : UI.border}`, background: on ? UI.accent : "transparent", color: on ? "#000" : UI.text, cursor: "pointer", fontSize: 12 });
  const hidden = sel?.fx ? C.meshesHidden(sel.fx) : 0;
  return (
    <div style={{ display: "grid", gridTemplateColumns: "minmax(280px, 1fr) minmax(360px, 1.4fr)", gap: 16, color: UI.text }}>
      <div style={{ background: UI.panel, border: `1px solid ${UI.border}`, borderRadius: 12, padding: 12, minWidth: 0 }}>
        <input value={query} onChange={(e) => setQuery(e.target.value)} placeholder="Search auras, packs, ids" style={{ width: "100%", padding: 8, borderRadius: 8, border: `1px solid ${UI.border}`, background: UI.bg, color: UI.text }} />
        <div style={{ display: "flex", flexWrap: "wrap", gap: 6, margin: "10px 0" }}>
          {KINDS.map(([k, n]) => <button key={k} style={chip(kind === k)} onClick={() => setKind(k)}>{n}{list ? ` ${k === "all" ? list.length : list.filter((e) => e.kind === k).length}` : ""}</button>)}
        </div>
        {error && <div style={{ color: "#ff6b6b" }}>{error}</div>}
        {!list && !error && <div style={{ color: UI.dim }}>Loading every aura...</div>}
        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fill, minmax(104px, 1fr))", gap: 8 }}>
          {slice.map((e) => (
            <button key={e.id} onClick={() => setSel(e)} title={e.id} style={{ background: UI.bg, border: `1px solid ${sel?.id === e.id ? UI.accent : UI.border}`, borderRadius: 10, padding: 4, cursor: "pointer", color: UI.text, textAlign: "left" }}>
              <div style={{ aspectRatio: "4 / 3", borderRadius: 6, background: thumbs[e.id] ? `center / cover url(${thumbs[e.id]})` : "#17151b" }} />
              <div style={{ fontSize: 12, fontWeight: 700, marginTop: 4, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{e.name}</div>
              <div style={{ fontSize: 10, color: e.kind === "special" ? UI.on : UI.dim }}>{e.kind === "rarity" ? "1 in " + C.commas(e.odds || 0) : e.kind === "vfx" ? e.pack : KIND_NAME[e.kind]}</div>
            </button>
          ))}
        </div>
        {pages > 1 && <div style={{ display: "flex", gap: 8, alignItems: "center", justifyContent: "center", marginTop: 10 }}>
          <button style={chip(false)} disabled={page === 0} onClick={() => setPage(page - 1)}>Prev</button>
          <span style={{ fontSize: 12, color: UI.dim }}>Page {page + 1} / {pages} ({shown.length})</span>
          <button style={chip(false)} disabled={page >= pages - 1} onClick={() => setPage(page + 1)}>Next</button>
        </div>}
      </div>
      <div style={{ background: UI.panel, border: `1px solid ${UI.border}`, borderRadius: 12, padding: 12, minWidth: 0 }}>
        <div ref={viewHost} style={{ height: 460, borderRadius: 10, overflow: "hidden", position: "relative" }} />
        <div ref={thumbHost} style={{ position: "absolute", left: -10000, top: 0, width: 192, height: 144 }} />
        <div style={{ display: "flex", flexWrap: "wrap", gap: 8, alignItems: "center", marginTop: 10 }}>
          {(["Original", "R6", "R15"] as const).map((r) => r === "Original" && sel?.kind !== "model" ? null :
            <button key={r} style={chip(rig === r || (r === "R6" && rig === "Original" && sel?.kind !== "model"))} onClick={() => setRig(r)}>{r}</button>)}
          <button style={chip(walk)} onClick={() => setWalk(!walk)}>Walk in a circle</button>
          {sel?.kind === "builtin" && sel.id !== "lightning" && <label style={{ fontSize: 12 }}>Colour <input type="color" value={color} onChange={(e) => setColor(e.target.value)} /></label>}
          <span style={{ fontSize: 11, color: UI.dim, marginLeft: "auto" }}>{stats.particles} particles, {stats.prims} parts</span>
        </div>
        {sel && <div style={{ marginTop: 10 }}>
          <div style={{ fontSize: 20, fontWeight: 800 }}>{sel.name} {sel.ownerOnly && <span style={{ fontSize: 11, color: UI.on, border: `1px solid ${UI.on}`, borderRadius: 999, padding: "1px 8px" }}>owner only</span>}</div>
          <div style={{ fontSize: 12, color: UI.dim }}>
            {KIND_NAME[sel.kind]}{sel.pack ? " · " + sel.pack : ""}{sel.kind === "model" ? sel.ownerOnly ? "" : rule?.enabled === false ? " · Excluded from RNG" : odds ? " · Rarity " + C.commas(odds) : "" : odds ? " · 1 in " + C.commas(odds) : ""} · id <code style={{ color: UI.accent }}>{sel.id}</code>
            <button style={{ ...chip(false), marginLeft: 6, padding: "1px 8px" }} onClick={() => navigator.clipboard?.writeText(sel.id)}>Copy id</button>
          </div>
          {sel.desc && <div style={{ fontSize: 13, marginTop: 6 }}>{sel.desc}</div>}
          <div style={{ fontSize: 11, color: UI.dim, marginTop: 8, lineHeight: 1.5 }}>
            {sel.kind === "model" && (rig === "Original" ? "Showing the original AURAS.rbxm dummy. " : "Showing the aura on a standard " + rig + " avatar. ")}
            {sel.id === "gothic_tomes" && "A simplified stand-in: in game Gothic Tomes builds the owner's book model, turns its pages and plays its music. "}
            {sel.kind === "builtin" && ["fire", "sparkles", "smoke"].includes(sel.id) && "Roblox's own Fire / Sparkles / Smoke, drawn here as particles that look like them. "}
            {hidden > 0 && `${hidden} uploaded mesh part(s) are not drawn (their effects still play). `}
            {stats.missingTextures > 0 && `${stats.missingTextures} particle picture(s) could not be fetched from Roblox and show as faint dots. `}
            Approximate: no glow / bloom, beams always face the camera, trails show only while moving.
          </div>
        </div>}
      </div>
    </div>
  );
}
