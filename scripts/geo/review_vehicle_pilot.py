"""Offline standalone regional pilot: explicitly not an existing-network attachment."""
import argparse,json,pathlib
from actual_catalogue import normalize,verify_pack
from connect_catalogue import connect
from vehicle_access_pilot import mark_profile_pack,baseline_seeds
from prepare_osm import demand

def run(directory,cat,baseline,source_id):
    graph=json.loads((directory/"graph.json").read_text())
    demand(graph["status"]=="profile-candidate-only","Expected isolated pilot graph")
    profile=graph["pilot_profile"]["maximum_loaded_axle_t"]
    proof={int(k):v for k,v in graph["pilot_admitted_ways"].items()}
    # Temporary in-memory view for the existing route builder only.
    pack=connect({**graph,"status":"candidate-only"},cat)
    verify_pack(graph,pack)
    mark_profile_pack(graph,pack,profile,proof)
    pack["pilot_scope"]="standalone-regional-not-network-attached"
    seeds=baseline_seeds(baseline)
    scope=next(s for s in json.loads((baseline/"source-plan.json").read_text())["sources"] if s["world"]=="eu" and s["source_id"]==source_id)
    targets=set(scope["city_ids"])-set(seeds)
    cs=pack["corridors"]
    restricted=[c for c in cs if c["pilot_axle_limits_t"]]
    linked={c[k] for c in cs for k in ("from_city_id","to_city_id")}
    limited={c[k] for c in restricted for k in ("from_city_id","to_city_id")}
    result={"region":graph["region"],"profile_t":profile,"targets":len(targets),"standalone_target_ids":sorted(targets&linked),"standalone_restricted_target_ids":sorted(targets&limited),"standalone_corridors":len(cs),"standalone_corridors_using_axle_tags":len(restricted),"already_covered_city_ids_in_standalone":sorted(set(seeds)&linked),"status":"private-profile-candidate-only"}
    (directory/"standalone-profile-candidates.json").write_text(json.dumps(pack,separators=(",",":"),ensure_ascii=False))
    (directory/"standalone-summary.json").write_text(json.dumps(result,indent=2))
    print(json.dumps(result),flush=True)

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    for n in ("directory","catalogue","baseline"):p.add_argument("--"+n,type=pathlib.Path,required=True)
    p.add_argument("--source-id",required=True);a=p.parse_args()
    cat,_=normalize(json.loads(a.catalogue.read_text(encoding="utf-8-sig")))
    run(a.directory,cat,a.baseline,a.source_id)
