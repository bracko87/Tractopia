"""Read-only journey rehearsal on a prepared candidate graph. Never activates roads or stops."""
import argparse, json, pathlib, sys
from prepare_osm import shortest, demand

def route_facilities(route, edges, facilities, edge_index=None):
    if not route:return []
    by_id=edge_index if edge_index is not None else {e["id"]:e for e in edges}
    offsets={route["from_road_node"]:0};offset=0
    for ref in route["edge_ids"]:
        e=by_id[ref]
        offset+=e["distance_m"]
        offsets.setdefault(e["to"],offset)
    found=[]
    for f in facilities:
        node=f.get("candidate_road_node")
        if node in offsets:
            found.append({"osm_ref":f["osm_ref"],"name":f["name"],"kind":f["kind"],"road_anchor_offset_m":offsets[node],
                          "facility_to_anchor_m":f.get("candidate_distance_m"),"exact_road_node":f.get("exact_road_node")==node,
                          "direction_confirmed":False,"access_confirmed":False,"overnight_confirmed":False})
    return sorted(found,key=lambda f:(f["road_anchor_offset_m"],f["osm_ref"]))

def rehearse(d, names):
    demand(d.get("version")==1 and d.get("status")=="candidate-only" and d.get("world") in ("eu","na"),"Expected candidate-only regional graph")
    nodes={int(k):v for k,v in d["junctions"].items()}
    endpoints=[]
    for name in names:
        m=[p for p in d["place_candidates"] if (p["name"].casefold()==name.casefold() or p["osm_ref"]==name) and p["candidate_road_node"] in nodes]
        demand(len(m)==1,"Place needs exactly one proposed road anchor; use its source ID: "+name)
        endpoints.append(m[0])
    a,b=endpoints
    route=shortest(nodes,d["edges"],d["turn_restrictions"],a["candidate_road_node"],b["candidate_road_node"])
    stops=route_facilities(route,d["edges"],d["facility_candidates"])
    return {"status":"candidate-route-found" if route else "no-candidate-route","world":d["world"],"region":d["region"],
            "source_sha256":d["source"]["sha256"],"from":a["name"],"to":b["name"],"road_anchor_offsets_m":[a["candidate_distance_m"],b["candidate_distance_m"]],
            "road_distance_m":route["distance_m"] if route else None,"directed_segments":len(route["edge_ids"]) if route else 0,
            "facility_candidates_along_route":len(stops),"overnight_confirmed":0,"city_access_confirmed":False,"route":route,"facilities":stops}

if __name__=="__main__":
    try:
        p=argparse.ArgumentParser(description=__doc__);p.add_argument("graph",type=pathlib.Path);p.add_argument("origin");p.add_argument("destination");p.add_argument("--summary-only",action="store_true");a=p.parse_args()
        demand(a.graph.is_file() and a.graph.stat().st_size<=512*1024*1024,"Bounded candidate graph required")
        d=json.loads(a.graph.read_text(encoding="utf-8"));result=rehearse(d,[a.origin,a.destination])
        if a.summary_only:result={k:v for k,v in result.items() if k not in ("route","facilities")}
        print(json.dumps(result,indent=2,ensure_ascii=False))
    except Exception as e:print(str(e),file=sys.stderr);sys.exit(1)
