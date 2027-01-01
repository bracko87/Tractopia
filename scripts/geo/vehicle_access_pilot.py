"""Private offline axle-load pilot. Never imports, activates or changes the general network."""
import argparse, collections, hashlib, json, pathlib, re
from decimal import Decimal
from prepare_osm import directions, read_extract, compact, nearest_nodes, audit, demand
from actual_catalogue import normalize, verify_pack
from recover_access import recover

def axle_limit(value):
    # Plain metric-tonne values only; units, conditions and ambiguous data stay held.
    if not isinstance(value,str) or not re.fullmatch(r"[0-9]{1,3}(?:\.[0-9]{1,3})?",value):
        return None
    n=Decimal(value)
    return n if 0<n<=100 else None

def eligible(profile, limit):
    p=axle_limit(profile); l=axle_limit(limit)
    return p is not None and l is not None and p<=l

def policy(profile, admitted):
    demand(axle_limit(profile) is not None,"Known loaded axle profile required")
    def check(wid,tags):
        ds,reason=directions(tags)
        if ds or reason!="conditional-or-vehicle-limit":return ds,reason
        if not eligible(profile,tags.get("maxaxleload")) or any(k.endswith(":conditional") for k in tags):
            return ds,reason
        # Removing only the one understood tag must pass ALL original checks.
        remaining={k:v for k,v in tags.items() if k!="maxaxleload"}
        result,why=directions(remaining)
        if result:admitted[wid]={"maxaxleload":tags["maxaxleload"],"directions":list(result)}
        return result,why
    return check

def baseline_seeds(directory):
    covered=collections.defaultdict(set)
    for f in directory.glob("*-actual-corridors.json"):
        p=json.loads(f.read_text())
        if p["world"]!="eu":continue
        for c in p["corridors"]:
            for side,point in [("from",0),("to",-1)]:
                covered[c[side+"_city_id"]].add((c[side+"_road_node"],tuple(c["display_points"][point])))
    return {cid:[{"node":n,"coordinate":list(xy)} for n,xy in sorted(ps)] for cid,ps in covered.items()}

def mark_profile_pack(graph,pack,profile,admitted):
    idx={e["id"]:e for e in graph["edges"]}
    # Keep all replayed paths, but distinguish whether a newly admitted restricted way is used.
    for c in pack["corridors"]:
        used={idx[e]["way"] for e in c["source_edge_ids"] if idx[e]["way"] in admitted}
        limits={str(w):admitted[w]["maxaxleload"] for w in sorted(used)}
        for eid in c["source_edge_ids"]:
            e=idx[eid]
            if e["way"] in admitted:
                demand(eligible(profile,admitted[e["way"]]["maxaxleload"]) and int(eid.rsplit(":",1)[1]) in admitted[e["way"]]["directions"],"Pilot route violates axle or direction")
        c["pilot_axle_limits_t"]=limits
        c["pilot_min_limit_t"]=str(min(map(Decimal,limits.values()))) if limits else None
        c["status"]="profile-candidate-only"
    pack["status"]="profile-candidate-only"
    pack["pilot_profile"]={"maximum_loaded_axle_t":profile,"synthetic_test_profile":True,"unknown_vehicle_eligible":False}
    pack["general_network_eligible"]=False
    return pack

def build(source,receipt,region,profile,cat,seeds,targets):
    import osmium
    with source.open("rb") as f:sha=hashlib.file_digest(f,"sha256").hexdigest()
    demand(sha==receipt["sha256"] and source.stat().st_size==receipt["received_bytes"],"Source receipt mismatch")
    reader=osmium.io.Reader(str(source))
    try:stamp=reader.header().get("osmosis_replication_timestamp")
    finally:reader.close()
    demand(stamp==receipt["snapshot"],"Source snapshot mismatch")
    admitted={}
    h=read_extract(source,set(),True,way_policy=policy(profile,admitted))
    admitted={wid:v for wid,v in admitted.items() if wid in h.ways}
    coords={n:h.coords[n] for _,_,refs in h.ways.values() for n in refs}
    eu=next(w for w in cat["worlds"] if w["world"]=="eu")
    city_items=[{"city_id":c["id"],"coordinate":[c["lon"],c["lat"]]} for c in eu["cities"] if c["country"]=="PL"]
    anchors=nearest_nodes(city_items,coords)
    facilities=nearest_nodes(h.facilities,coords)
    for f in facilities:
        f["exact_road_node"]=int(f["osm_ref"][1:]) if f["osm_ref"].startswith("n") and int(f["osm_ref"][1:]) in coords else None
    extra={a["candidate_road_node"] for a in anchors+facilities if a["candidate_road_node"] is not None}
    # Keep baseline anchor nodes even if compacting the newly allowed graph changes junctions.
    extra.update(a["node"] for aa in seeds.values() for a in aa if a["node"] in coords and coords[a["node"]]==a["coordinate"])
    nodes,edges=compact(h.ways,h.coords,extra,h.turns)
    source_meta={"url":receipt["source_url"],"sha256":sha,"snapshot":stamp,"bytes":source.stat().st_size,"attribution":"© OpenStreetMap contributors","licence":"ODbL 1.0","terms":"https://www.openstreetmap.org/copyright"}
    graph={"version":1,"status":"candidate-only","world":"eu","country":"PL","region":region,"source":source_meta,"junctions":{str(k):v for k,v in nodes.items()},"coordinates":{str(k):v for k,v in coords.items()},"edges":edges,"turn_restrictions":h.turns,"facility_candidates":facilities}
    pack=recover(graph,cat,targets,seeds)
    verify_pack(graph,pack)
    mark_profile_pack(graph,pack,profile,admitted)
    graph["status"]="profile-candidate-only"
    graph["pilot_profile"]=pack["pilot_profile"]
    graph["pilot_admitted_ways"]={str(k):v for k,v in sorted(admitted.items())}
    graph["audit"]={**audit(nodes,edges),"retained_ways":len(h.ways),"admitted_axle_ways":len(admitted),"hold_counts":dict(h.holds)}
    return graph,pack

def main():
    p=argparse.ArgumentParser(description=__doc__)
    for n in ("source","receipt","catalogue","baseline","output"):p.add_argument("--"+n,type=pathlib.Path,required=True)
    p.add_argument("--region",required=True);p.add_argument("--profile",choices=["8","11.5"],required=True)
    p.add_argument("--source-id",required=True)
    a=p.parse_args()
    cat,_=normalize(json.loads(a.catalogue.read_text(encoding="utf-8-sig")))
    seeds=baseline_seeds(a.baseline)
    plan=json.loads((a.baseline/"source-plan.json").read_text())
    scope=next(s for s in plan["sources"] if s["world"]=="eu" and s["source_id"]==a.source_id)
    targets=sorted(set(scope["city_ids"])-set(seeds))
    graph,pack=build(a.source,json.loads(a.receipt.read_text()),a.region,a.profile,cat,seeds,targets)
    a.output.mkdir(parents=True,exist_ok=False)
    for name,obj in [("graph.json",graph),("profile-candidates.json",pack)]:
        (a.output/name).write_text(json.dumps(obj,separators=(",",":"),ensure_ascii=False))
    linked={c[k] for c in pack["corridors"] for k in ("from_city_id","to_city_id")}&set(targets)
    restricted=[c for c in pack["corridors"] if c["pilot_axle_limits_t"]]
    result={"region":a.region,"profile_t":a.profile,"targets":len(targets),"linked_targets":len(linked),"linked_target_ids":sorted(linked),"corridors":len(pack["corridors"]),"corridors_using_axle_tags":len(restricted),"restricted_linked_target_ids":sorted({c[k] for c in restricted for k in ("from_city_id","to_city_id")}&set(targets)),"graph":graph["audit"],"source":graph["source"],"status":"private-profile-candidate-only"}
    (a.output/"summary.json").write_text(json.dumps(result,indent=2))
    print(json.dumps(result,indent=2),flush=True)

if __name__=="__main__":main()
