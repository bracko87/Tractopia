"""Cumulative offline sparse expansion, with exact-OSM-node seam proposals."""
import argparse, collections, hashlib, json, pathlib, sys, zipfile
from prepare_osm import demand, shortest, search_index
from connect_catalogue import pair_candidates, build_corridor, connect, connectivity
from actual_catalogue import normalize, summarize, verify_pack, match_published

def read(p):
    return json.loads(p.read_text(encoding="utf-8-sig"))
def write(p,d):
    with p.open("x",encoding="utf-8") as f:json.dump(d,f,ensure_ascii=False,separators=(",",":"))

def seam_graph(a,b):
    demand(a["world"]==b["world"] and a["status"]==b["status"]=="candidate-only","Cross-world or invalid seam")
    shared=set(a["junctions"])&set(b["junctions"])
    if not shared:return None
    coords=dict(a["coordinates"])
    for n,p in b["coordinates"].items():
        if n in coords and coords[n]!=p:
            # Snapshot disagreement: do not infer a shared road from conflicting coordinates.
            return None
        coords[n]=p
    nodes={**a["junctions"],**b["junctions"]}
    edges={}; rules=set()
    for label,g in (("a",a),("b",b)):
        rules.update(tuple(r) for r in g["turn_restrictions"])
        for e in g["edges"]:
            key=(e["way"],tuple(e["nodes"]))
            if key in edges:
                demand(edges[key]["distance_m"]==e["distance_m"],"Conflicting identical road segment")
                edges[key]["source_members"].append(label)
            else:edges[key]={**e,"id":label+":"+e["id"],"source_members":[label]}
    facilities={}
    ambiguous=set()
    for g in (a,b):
        for f in g["facility_candidates"]:
            ref=f["osm_ref"]
            if ref in facilities and facilities[ref]!=f:ambiguous.add(ref)
            else:facilities[ref]=f
    sources=[a["source"],b["source"]]
    digest=hashlib.sha256("|".join(x["sha256"] for x in sources).encode()).hexdigest()
    return {"version":1,"status":"candidate-only","world":a["world"],"country":a["country"]+"/"+b["country"],
            "region":a["region"]+" / "+b["region"],"source":{"sha256":digest,"kind":"composite-source-identity","sources":sources,"attribution":"© OpenStreetMap contributors","licence":"ODbL 1.0","terms":"https://www.openstreetmap.org/copyright"},
            "junctions":nodes,"coordinates":coords,"edges":list(edges.values()),"turn_restrictions":sorted(rules),
            "facility_candidates":[f for ref,f in facilities.items() if ref not in ambiguous],"shared_junctions":len(shared)}

def seam_candidates(a,b,catalogue):
    graph=seam_graph(a,b)
    if graph is None:return None,None,{"reason":"no-identical-shared-junction-or-coordinate-conflict","shared_junctions":0}
    world=next(w for w in catalogue["worlds"] if w["world"]==graph["world"])
    real={c["id"]:c for c in world["cities"]}; byside=[]
    for g in (a,b):
        found={}
        for c in g.get("catalogue_cities",[]):
            cid=c["city_id"]; node=c.get("candidate_road_node")
            if cid in real and node is not None and str(node) in g["junctions"] and real[cid]["country"]==g["country"]:
                found[cid]={**c,"country":real[cid]["country"],"region":real[cid]["region"]}
        byside.append(found)
    # Anchor endpoints must be sourced on different fragments, not merely two cities in an overlap.
    one,two=byside; both=set(one)&set(two)
    cities={**{k:v for k,v in one.items() if k not in both},**{k:v for k,v in two.items() if k not in both}}
    owners={k:("a" if k in one else "b") for k in cities}
    occupied=collections.Counter(c["candidate_road_node"] for c in cities.values())
    anchors={k:c["candidate_road_node"] for k,c in cities.items() if occupied[c["candidate_road_node"]]==1}
    nodes={int(k):v for k,v in graph["junctions"].items()}; index={e["id"]:e for e in graph["edges"]}
    pairs=[(d,x,y) for d,x,y in pair_candidates(nodes,graph["edges"],anchors) if owners[x]!=owners[y]]
    corridors=[]; retained=0; attempts=0; prepared=search_index(graph["edges"],graph["turn_restrictions"])
    for _,x,y in pairs[:8]:
        if retained>=2:break
        attempts+=1;added=[]
        for u,v in ((x,y),(y,x)):
            route=shortest(nodes,graph["edges"],graph["turn_restrictions"],anchors[u],anchors[v],prepared)
            if not route:continue
            sources={e["source_members"][0] for eid in route["edge_ids"] if len((e:=index[eid])["source_members"])==1}
            if sources!={"a","b"}:continue
            try:added.append(build_corridor(graph,route,cities[u],cities[v],index))
            except ValueError:continue
        if added:corridors.extend(added);retained+=1
    selected={c[k] for c in corridors for k in ("from_city_id","to_city_id")}
    citylist=[c for k,c in cities.items() if k in selected]
    pack={"version":1,"status":"candidate-only","world":graph["world"],"country":graph["country"],"region":graph["region"],
          "source":graph["source"],"source_scope":{"shared_junctions":graph["shared_junctions"],"administrative_scope_confirmed":False},"catalogue_kind":world["kind"],"cities":citylist,"corridors":corridors,"held":[],"unresolved_anchors":[]}
    pack["audit"]=connectivity(citylist,corridors)
    verify_pack(graph,pack)
    return graph,pack,{"shared_junctions":graph["shared_junctions"],"attempted_pairs":attempts,"directed_candidates":len(corridors),"reason":"candidate-only" if corridors else "no-cross-fragment-route"}

def retain_unique(pack,seen):
    # Existing verified candidate geometry wins. New alternatives are held, not added as duplicate runtime directions.
    retained=[];held=0
    for c in pack["corridors"]:
        key=(pack["world"],c["from_city_id"],c["to_city_id"])
        if key in seen:held+=1;continue
        seen.add(key);retained.append(c)
    pack={**pack,"corridors":retained,"audit":{**pack["audit"],**connectivity(pack["cities"],retained)}}
    pack["audit"].update({"directed_corridors":len(retained),"selected_facility_records":sum(len(c["selected_facilities"]) for c in retained),"cumulative_alternative_directions_held":held,"confirmed_city_connections":0,"activated":0})
    return pack,held

def packaged_baseline(directory,package,export_sha):
    """Reuse the previous replay evidence only when every candidate pack matches the saved ZIP exactly."""
    files=sorted(directory.glob("*-actual-corridors.json"))
    with zipfile.ZipFile(package) as z:
        names=z.namelist()
        demand(len(names)==len(set(names)) and z.testzip() is None,"Invalid prior review ZIP")
        demand({n for n in names if n.endswith("-actual-corridors.json")}=={f.name for f in files},"Previous review pack-set mismatch")
        b=(directory/"audit.json").read_bytes()
        demand(b==z.read("audit.json"),"Prior audit differs from saved review")
        audit=json.loads(b)
        demand(audit["status"]=="candidate-only" and audit["catalogue_sha256"]==export_sha,"Prior review catalogue mismatch")
        for f in files:demand(f.read_bytes()==z.read(f.name),"Prior candidate pack differs from saved review: "+f.name)
    return audit,files

def main():
    q=argparse.ArgumentParser(description=__doc__);q.add_argument("export",type=pathlib.Path);q.add_argument("--out",required=True,type=pathlib.Path);q.add_argument("--baseline",required=True,type=pathlib.Path);q.add_argument("--baseline-graphs",required=True,type=pathlib.Path);q.add_argument("--baseline-package",type=pathlib.Path);q.add_argument("--graphs",required=True,type=pathlib.Path);q.add_argument("--seams",type=pathlib.Path);q.add_argument("--prebuilt",type=pathlib.Path);q.add_argument("--published",nargs="*",type=pathlib.Path,default=[]);a=q.parse_args()
    catalogue,status=normalize(read(a.export));a.out.mkdir(parents=True,exist_ok=False)
    packs=[];seen=set();baseline_count=0;replayed=0;duplicates=0;previous=None;prior_replays=0
    export_sha=hashlib.sha256(a.export.read_bytes()).hexdigest()
    if a.baseline_package:
        previous,baseline_files=packaged_baseline(a.baseline,a.baseline_package,export_sha)
        prior_replays=previous.get("total_replay_evidence_count",previous["replayed_candidate_corridors"])
    else:baseline_files=sorted(a.baseline.glob("*-actual-corridors.json"))
    for f in baseline_files:
        pack=read(f)
        if previous is None:
            g=a.baseline_graphs/(f.name.replace("-actual-corridors.json",".json"))
            graph=read(g);demand(graph["source"]["sha256"]==pack["source"]["sha256"],"Baseline source mismatch")
            replayed+=verify_pack(graph,pack)
        retained,held=retain_unique(pack,seen)
        demand(held==0,"Baseline duplicate direction: reconcile before expansion");baseline_count+=len(pack["corridors"])
        if previous is not None:
            packs.append(pack)
            with (a.out/f.name).open("xb") as o:o.write(f.read_bytes())
        else:packs.append(retained);write(a.out/("base-"+f.name),retained)
    if previous is not None:
        demand(baseline_count==previous["total_directed_corridors"],"Prior directed total mismatch")
        summary=summarize(catalogue,packs,status)
        for w,r in summary.items():
            for k in ("catalogue_cities","cities_with_any_candidate","directed_candidate_corridors","activated"):
                demand(r[k]==previous["worlds"][w][k],"Prior aggregate coverage mismatch")

    graph_files=sorted(a.graphs.glob("*-candidates.json"));graph_holds=[];processed_graphs=0
    for f in graph_files:
        graph=read(f)
        try:
            prebuilt=a.prebuilt/(f.stem+"-actual-corridors.json") if a.prebuilt else None
            if prebuilt and prebuilt.exists():
                pack=read(prebuilt)
                demand(pack["source"]["sha256"]==graph["source"]["sha256"] and pack["region"]==graph["region"],"Prebuilt source mismatch")
            else:pack=connect(graph,catalogue)
        except ValueError as exc:
            graph_holds.append({"source":f.stem,"reason":str(exc)})
            print(f"{f.stem} held: {exc}",file=sys.stderr,flush=True);continue
        pack["source_scope"]={"major_secondary":bool(graph["audit"].get("major_secondary")),"bounds":graph["audit"].get("source_bounds"),"administrative_scope_confirmed":False}
        processed_graphs+=1
        replayed+=verify_pack(graph,pack);pack,held=retain_unique(pack,seen);duplicates+=held;packs.append(pack)
        out=a.out/("expanded-"+f.stem+"-actual-corridors.json")
        if out.exists():out=a.out/("new-"+out.name)
        write(out,pack)
        print(f"{f.stem}: {len(pack['corridors'])} new, {held} alternatives held",file=sys.stderr,flush=True)
    seam_reports=[]
    for x,y in read(a.seams) if a.seams else []:
        def resolve(name):
            p=a.graphs/(name+"-candidates.json")
            return p if p.exists() else a.baseline_graphs/(name+"-candidates.json")
        p1,p2=resolve(x),resolve(y)
        if not(p1.exists() and p2.exists()):seam_reports.append({"pair":[x,y],"reason":"source-missing"});continue
        try:g,pack,info=seam_candidates(read(p1),read(p2),catalogue)
        except ValueError as exc:seam_reports.append({"pair":[x,y],"reason":str(exc)});continue
        info["pair"]=[x,y]
        if pack:
            replayed+=len(pack["corridors"]);pack,held=retain_unique(pack,seen);duplicates+=held;info["new_directed_candidates"]=len(pack["corridors"]);packs.append(pack)
            out=a.out/("seam-"+x+"-"+y+"-actual-corridors.json")
            if out.exists():out=a.out/("new-"+out.name)
            write(out,pack)
        seam_reports.append(info);print("seam",x,y,info.get("new_directed_candidates",0),file=sys.stderr,flush=True)
    gaps=[];worlds=summarize(catalogue,packs,status,gaps)
    ref=match_published(catalogue,[read(p) for p in a.published])
    report={"version":1,"status":"candidate-only","catalogue_sha256":hashlib.sha256(a.export.read_bytes()).hexdigest(),"worlds":worlds,
            "baseline_directed_corridors":baseline_count,"new_directed_corridors":len(seen)-baseline_count,"total_directed_corridors":len(seen),"replayed_candidate_corridors":replayed,
            "baseline_replay_evidence_count":prior_replays,"total_replay_evidence_count":prior_replays+replayed,"baseline_package_sha256":hashlib.sha256(a.baseline_package.read_bytes()).hexdigest() if a.baseline_package else None,"alternative_directions_held":duplicates,"regional_graphs_prepared":len(graph_files),"regional_graphs_processed":processed_graphs,"held_regional_graphs":graph_holds,"seam_checks":seam_reports,"published_scope_held":len(ref),
            "regions_processed":[{"world":p["world"],"region":p["region"],"cities":len(p["cities"]),"corridors":len(p["corridors"]),"facilities":p["audit"]["selected_facility_records"]} for p in packs],
            "notes":"Complete catalogue audited; regional source coverage is incomplete. No city/road activation or runtime DB writes."}
    write(a.out/"audit.json",report);write(a.out/"unconnected-city-gaps.json",gaps);write(a.out/"published-scope-held.json",ref)
    print(json.dumps({**report,"worlds":{w:{k:v for k,v in r.items() if k!="regions"} for w,r in worlds.items()}},indent=2))
if __name__=="__main__":main()
