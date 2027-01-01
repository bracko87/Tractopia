"""Private profile seams. Preserve restriction proof; never write a generic route pack."""
import argparse, collections, hashlib, json, pathlib
from prepare_osm import demand,distance,search_index
from expand_catalogue import seam_graph
from recover_access import bounded_route
from connect_catalogue import build_corridor,connectivity
from actual_catalogue import normalize,verify_pack
from vehicle_access_pilot import mark_profile_pack,baseline_seeds,eligible

def load(p):return json.loads(p.read_text())
def write(p,x):p.write_text(json.dumps(x,separators=(",",":"),ensure_ascii=False))
def merge(a,b):
    demand(a["status"]=="profile-candidate-only" and b["status"] in ("profile-candidate-only","candidate-only"),"Invalid seam inputs")
    profile=a["pilot_profile"]
    demand(b.get("pilot_profile",profile)==profile,"Profile mismatch")
    demand(a["source"].get("snapshot") and a["source"]["snapshot"]==b["source"].get("snapshot"),"Source snapshot mismatch")
    wa,wb=({e["way"] for e in g["edges"]} for g in (a,b))
    pa,pb=({int(k):v for k,v in g.get("pilot_admitted_ways",{}).items() if int(k) in ways} for g,ways in ((a,wa),(b,wb)))
    for w in wa&wb:
        demand(pa.get(w)==pb.get(w),"Overlapping way restriction evidence disagrees")
    shared=set(a["junctions"])&set(b["junctions"])
    g=seam_graph({**a,"status":"candidate-only"},{**b,"status":"candidate-only"})
    if g is None:return None,{"shared_junctions":len(shared),"reason":"no-identical-shared-junction-or-coordinate-conflict"}
    proof={**pa,**pb}
    exclusive_a,exclusive_b=wa-wb,wb-wa
    for e in g["edges"]:
        w=e["way"]
        if w in proof:
            demand(eligible(profile["maximum_loaded_axle_t"],proof[w]["maxaxleload"]) and int(e["id"].rsplit(":",1)[1]) in proof[w]["directions"],"Seam edge restriction mismatch")
        e["exclusive_source"]="a" if w in exclusive_a else "b" if w in exclusive_b else None
    g.update(status="profile-candidate-only",pilot_profile=profile,pilot_admitted_ways={str(k):v for k,v in proof.items()})
    return g,{"shared_junctions":len(shared),"reason":"merged-profile-only"}

def endpoint(c,n,coords):
    xy=[c["lon"],c["lat"]]
    return {"city_id":c["id"],"name":c["name"],"country":c["country"],"region":c["region"],"coordinate":xy,"candidate_road_node":n,"candidate_distance_m":round(distance(xy,coords[str(n)])),"access_verified":False}

def anchors(pack,real,graph):
    ids={c[k] for c in pack["corridors"] for k in ("from_city_id","to_city_id")}
    return {c["city_id"]:endpoint(real[c["city_id"]],c["candidate_road_node"],graph["junctions"]) for c in pack["cities"] if c["city_id"] in ids and str(c["candidate_road_node"]) in graph["junctions"]}

def baseline_anchors(seeds,real,g):
    out={}
    for cid,options in seeds.items():
        valid=[x["node"] for x in options if g["junctions"].get(str(x["node"]))==x["coordinate"] and distance([real[cid]["lon"],real[cid]["lat"]],x["coordinate"])<=2500]
        if valid:out[cid]=endpoint(real[cid],min(valid),g["junctions"])
    return out

def routes(g,left,right,kind,kind_id,max_pairs=2):
    # Avoid ambiguous shared city/anchor ownership.
    used=collections.Counter(x["candidate_road_node"] for x in list(left.values())+list(right.values()))
    pairs=sorted((distance(x["coordinate"],y["coordinate"]),a,b) for a,x in left.items() for b,y in right.items() if a!=b and a not in right and b not in left and used[x["candidate_road_node"]]==used[y["candidate_road_node"]]==1)
    nodes={int(k):v for k,v in g["junctions"].items()}; idx={e["id"]:e for e in g["edges"]}; prepared=search_index(g["edges"],g["turn_restrictions"])
    cs=[]; records={};attempts=0;accepted=0
    for d,a,b in pairs[:30]:
        if d>150000 or accepted>=max_pairs:break
        attempts+=1;added=[]
        for x,y in ((left[a],right[b]),(right[b],left[a])):
            r=bounded_route(nodes,prepared,x["candidate_road_node"],y["candidate_road_node"],200000)
            if not r:continue
            if kind=="regional-seam" or kind=="generic-neighbor":
                if {idx[e]["exclusive_source"] for e in r["edge_ids"] if idx[e]["exclusive_source"]}!={"a","b"}:continue
            try:c=build_corridor(g,r,x,y,idx)
            except ValueError:continue
            added.append(c)
        if added:
            cs.extend(added);records[a]=left[a];records[b]=right[b];accepted+=1
    pack={"version":1,"status":"candidate-only","world":"eu","country":g["country"],"region":g["region"],"source":g["source"],"catalogue_kind":kind_id,"cities":list(records.values()),"corridors":cs,"held":[],"unresolved_anchors":[],"audit":connectivity(list(records.values()),cs)}
    verify_pack(g,pack)
    mark_profile_pack(g,pack,g["pilot_profile"]["maximum_loaded_axle_t"],{int(k):v for k,v in g["pilot_admitted_ways"].items()})
    pack["pilot_scope"]=kind
    return pack,{"attempted_pairs":attempts,"possible_pairs":len(pairs),"directions":len(cs),"accepted_pairs":accepted,"left_anchor_count":len(left),"right_anchor_count":len(right)}

def main():
    p=argparse.ArgumentParser()
    for n in ("pilot","baseline","catalogue","output"):p.add_argument("--"+n,type=pathlib.Path,required=True)
    a=p.parse_args();a.output.mkdir(exist_ok=True,parents=True)
    cat,_=normalize(load(a.catalogue));eu=next(w for w in cat["worlds"] if w["world"]=="eu");real={c["id"]:c for c in eu["cities"]};seeds=baseline_seeds(a.baseline)
    hashes=load(a.pilot/"baseline-pack-hashes.json")
    files=list(a.baseline.glob("*-actual-corridors.json"));demand(len(files)==len(hashes)==359,"Baseline pack count mismatch")
    for f in files:demand(hashlib.sha256(f.read_bytes()).hexdigest()==hashes[f.name],"Baseline bytes changed")
    report={"baseline_pack_count":len(files),"profiles":[]}
    generic_paths=sorted(a.baseline.glob("*graphs/*.json"))
    for profile in ("8","11.5"):
        aa,bb=[a.pilot/"pilot"/(name+"-"+profile) for name in ("lodzkie","wielkopolskie")]
        ga,gb=[load(d/"graph.json") for d in (aa,bb)];pa,pb=[load(d/"standalone-profile-candidates.json") for d in (aa,bb)]
        left,right=anchors(pa,real,ga),anchors(pb,real,gb)
        overlap=set(left)&set(right)
        left={k:v for k,v in left.items() if k not in overlap};right={k:v for k,v in right.items() if k not in overlap}
        g,info=merge(ga,gb)
        entry={"profile_t":profile,"regional_seam":info,"neighbor_reviews":[],"baseline_attachment":None}
        if g is not None:
            pack,x=routes(g,left,right,"regional-seam",eu["kind"])
            info.update(x);write(a.output/(profile+"-regional-seam-graph.json"),g);write(a.output/(profile+"-regional-seam-pack.json"),pack)
            exact=baseline_anchors(seeds,real,g)
            att,y=routes(g,{**left,**right},exact,"existing-anchor",eu["kind"]);entry["baseline_attachment"]=y
            write(a.output/(profile+"-existing-anchor-pack.json"),att)
        # Each retained generic graph is checked for shared junctions, exact snapshot, and exact existing-city anchors.
        for f in generic_paths:
            h=load(f)
            if h["world"]!="eu":continue
            for name,pg,pl in (("lodzkie",ga,left),("wielkopolskie",gb,right)):
                shared=len(set(pg["junctions"])&set(h["junctions"]))
                x={"pilot_region":name,"generic_graph":f.name,"shared_junctions":shared,"directions":0}
                if not shared:x["reason"]="no-shared-junction"
                elif not baseline_anchors(seeds,real,h):x["reason"]="no-exact-existing-anchor"
                else:
                    try:
                        ng,why=merge(pg,h)
                        x.update(why)
                        if ng is not None:
                            exact=baseline_anchors(seeds,real,h)
                            pack,stats=routes(ng,pl,exact,"generic-neighbor",eu["kind"]);x.update(stats)
                            if pack["corridors"]:
                                stem=profile+"-"+name+"-"+f.stem
                                write(a.output/(stem+"-graph.json"),ng);write(a.output/(stem+"-pack.json"),pack)
                    except ValueError as exc:x["reason"]=str(exc)
                entry["neighbor_reviews"].append(x)
        report["profiles"].append(entry);print(profile,"regional",entry["regional_seam"],"baseline",entry["baseline_attachment"],"neighbor routes",sum(x["directions"] for x in entry["neighbor_reviews"]),flush=True)
    write(a.output/"audit.json",report)
if __name__=="__main__":main()
