"""Publish only a small, explicitly selected freight corridor candidate pack (offline)."""
import argparse,json,math,pathlib,sys
from prepare_osm import demand
from rehearse_route import rehearse

REST={"truck-stop","truck-parking","rest-area","service-area"}
SPACING_M=50_000
MIN_GAP_M=20_000
MAX_POINTS=250

def stops_for_corridor(facilities, length):
    """Bounded selection, not approval: rest facilities first; fuel only if none qualify."""
    eligible=[f for f in facilities if f.get("facility_to_anchor_m") is not None
              and 0<=f["facility_to_anchor_m"]<=500 and 0<=f["road_anchor_offset_m"]<=length]
    major=[f for f in eligible if f["kind"] in REST]
    pool=major if major else ([f for f in eligible if f["kind"]=="fuel-station"] if length>=SPACING_M else [])
    budget=max(1,math.ceil(length/SPACING_M))
    out=[];seen=set()
    # Distribute across equal-sized portions. Prefer truck parking/service areas and exact/near anchors.
    priority={"truck-stop":0,"truck-parking":0,"service-area":1,"rest-area":2,"fuel-station":3}
    for i in range(budget):
        lo=length*i/budget; hi=length*(i+1)/budget; middle=(lo+hi)/2
        choices=[f for f in pool if lo<=f["road_anchor_offset_m"]<hi or (i==budget-1 and f["road_anchor_offset_m"]==length)]
        choices=[f for f in choices if f["osm_ref"] not in seen and all(abs(f["road_anchor_offset_m"]-g["road_anchor_offset_m"])>=MIN_GAP_M for g in out)]
        if not choices:continue
        f=min(choices,key=lambda f:(priority[f["kind"]],not f.get("exact_road_node"),abs(f["road_anchor_offset_m"]-middle),f["facility_to_anchor_m"],f["osm_ref"]))
        out.append({**f,"direction_confirmed":False,"access_confirmed":False,"overnight_confirmed":False})
        seen.add(f["osm_ref"])
    return out

def simplify(points,tolerance_m=100):
    """Display polyline only; source length is never recalculated from simplified geometry."""
    demand(len(points)>=2,"Source corridor has no geometry")
    # Local projection for display simplification. Unwrap longitudes for dateline routes.
    unwrap=[]
    for lon,lat in points:
        if unwrap:
            while lon-unwrap[-1][0]>180:lon-=360
            while lon-unwrap[-1][0]<-180:lon+=360
        unwrap.append((lon,lat))
    mean_lat=sum(p[1] for p in unwrap)/len(unwrap)
    xy=[(lon*111320*max(.01,math.cos(math.radians(mean_lat))),lat*111320) for lon,lat in unwrap]
    keep={0,len(points)-1};stack=[(0,len(points)-1)]
    while stack:
        a,b=stack.pop();x,y=xy[a];dx=xy[b][0]-x;dy=xy[b][1]-y;den=dx*dx+dy*dy
        best_d=0;best=None
        for i in range(a+1,b):
            px,py=xy[i];t=max(0,min(1,((px-x)*dx+(py-y)*dy)/den)) if den else 0
            d=math.hypot(px-x-t*dx,py-y-t*dy)
            if d>best_d:best_d=d;best=i
        if best is not None and best_d>tolerance_m:
            keep.add(best);stack.extend([(a,best),(best,b)])
    result=[points[i] for i in sorted(keep)]
    # Don't silently increase geometry error for unusually complex corridors. Split during review.
    demand(len(result)<=MAX_POINTS,"Display geometry exceeds corridor budget; split at a freight junction")
    return result

def build_pack(graph, selections):
    demand(isinstance(selections,list) and 0<len(selections)<=500,"Select 1–500 specific freight corridor directions")
    seen=set();corridors=[];held=[]
    edge_index={e["id"]:e for e in graph["edges"]}
    for pair in selections:
        demand(isinstance(pair,list) and len(pair)==2 and all(isinstance(n,str) and n.strip() for n in pair),"Invalid corridor selection")
        demand(pair[0]!=pair[1] and tuple(pair) not in seen,"Duplicate or self corridor")
        seen.add(tuple(pair))
        result=rehearse(graph,pair)
        if not result["route"]:
            held.append({"from":result["from"],"to":result["to"],"reason":"No sourced directed route"});continue
        route=result["route"];geometry=[];edges=[]
        for eid in route["edge_ids"]:
            e=edge_index[eid]
            demand(not geometry or geometry[-1]==e["nodes"][0],"Discontinuous source path")
            geometry.extend(e["nodes"] if not geometry else e["nodes"][1:]);edges.append(e)
        raw=[graph["coordinates"][str(n)] for n in geometry]
        try:points=simplify(raw)
        except ValueError as exc:
            held.append({"from":result["from"],"to":result["to"],"reason":str(exc)});continue
        facilities=stops_for_corridor(result["facilities"],route["distance_m"])
        corridors.append({"from":result["from"],"to":result["to"],"from_road_node":route["from_road_node"],"to_road_node":route["to_road_node"],
                          "distance_m":route["distance_m"],"display_points":points,"source_edge_ids":route["edge_ids"],
                          "source_way_ids":list(dict.fromkeys(e["way"] for e in edges)),"source_geometry_points":len(raw),
                          "raw_facility_candidates":len(result["facilities"]),"selected_facilities":facilities,
                          "city_access_confirmed":False,"road_reviewed":False,"status":"candidate-only"})
    return {"version":1,"status":"candidate-only","world":graph["world"],"region":graph["region"],"source":graph["source"],
            "policy":{"facility_spacing_target_m":SPACING_M,"minimum_stop_separation_m":MIN_GAP_M,"maximum_display_points_per_corridor":MAX_POINTS,"display_geometry_tolerance_m":100},
            "corridors":corridors,"held":held,"audit":{"selected_directions":len(selections),"retained_corridors":len(corridors),"held":len(held),
            "source_segments_used":sum(len(c["source_edge_ids"]) for c in corridors),"source_geometry_points":sum(c["source_geometry_points"] for c in corridors),
            "display_geometry_points":sum(len(c["display_points"]) for c in corridors),"raw_facility_candidates":sum(c["raw_facility_candidates"] for c in corridors),
            "selected_facilities":sum(len(c["selected_facilities"]) for c in corridors),"overnight_confirmed":0,"activated":0}}

if __name__=="__main__":
    try:
        p=argparse.ArgumentParser(description=__doc__);p.add_argument("graph",type=pathlib.Path);p.add_argument("selection",type=pathlib.Path);p.add_argument("--out",required=True,type=pathlib.Path);a=p.parse_args()
        demand(a.graph.is_file() and a.graph.stat().st_size<=512*1024*1024,"Bounded candidate graph required")
        demand(a.selection.is_file() and a.selection.stat().st_size<=1024*1024,"Bounded selection file required")
        demand(not a.out.exists(),"Use a new output file")
        pack=build_pack(json.loads(a.graph.read_text()),json.loads(a.selection.read_text()))
        with a.out.open("x",encoding="utf-8") as f:json.dump(pack,f,ensure_ascii=False,separators=(",",":"))
        print(json.dumps({"world":pack["world"],"region":pack["region"],"audit":pack["audit"],"held":pack["held"]},indent=2))
    except Exception as e:print(str(e),file=sys.stderr);sys.exit(1)
