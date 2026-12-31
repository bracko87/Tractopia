"""Offline sparse city-corridor proposals. Actual city access and activation require review."""
import argparse,collections,heapq,json,math,pathlib,sys
from prepare_osm import COUNTRIES,demand,nearest_nodes,shortest,search_index
from rehearse_route import route_facilities
from simplify_corridors import simplify,stops_for_corridor
MAX_REGIONAL_CITIES=500

def pair_candidates(nodes, edges, anchors):
    """Road-topology nearest-neighbor cells. Undirected only for choosing pairs, never for routes."""
    adj=collections.defaultdict(list)
    for e in edges:
        a,b,d=e["from"],e["to"],e["distance_m"]
        adj[a].append((b,d));adj[b].append((a,d))
    best={n:(0,city) for city,n in anchors.items()}
    heap=[(0,c,n) for c,n in anchors.items()];heapq.heapify(heap)
    while heap:
        d,c,n=heapq.heappop(heap)
        if best.get(n)!=(d,c):continue
        for b,w in adj[n]:
            candidate=(d+w,c)
            if candidate<best.get(b,(math.inf,"")):
                best[b]=candidate;heapq.heappush(heap,(candidate[0],candidate[1],b))
    pairs={}
    for e in edges:
        a,b=e["from"],e["to"]
        if a not in best or b not in best:continue
        da,ca=best[a];db,cb=best[b]
        if ca==cb:continue
        k=tuple(sorted((ca,cb)));v=da+db+e["distance_m"]
        pairs[k]=min(pairs.get(k,math.inf),v)
    # At most four candidate neighbors per city, not all city pairs.
    chosen=set();near=collections.defaultdict(list)
    for (a,b),d in pairs.items():
        near[a].append((d,a,b));near[b].append((d,a,b))
    for options in near.values():chosen.update(sorted(options)[:4])
    return sorted(chosen)

def select_world(catalogue, world):
    if "worlds" not in catalogue:return catalogue
    demand(catalogue.get("version")==1 and isinstance(catalogue["worlds"],list),"Invalid combined catalogue")
    matches=[c for c in catalogue["worlds"] if c.get("world")==world]
    demand(len(matches)==1,"Combined catalogue needs exactly one matching world")
    return matches[0]

def catalog_region(graph,catalogue):
    world=graph["world"];country=graph["country"]
    demand(catalogue.get("world")==world and isinstance(catalogue.get("cities"),list),"Cross-world or invalid catalogue")
    demand(country in COUNTRIES[world] and len(catalogue["cities"])<=50000,"Invalid regional source or catalogue too large")
    seen=set();valid=[]
    for c in catalogue["cities"]:
        cid=str(c["id"]);demand(cid and cid not in seen and c["country"] in COUNTRIES[world] and isinstance(c["name"],str) and c["name"].strip() and math.isfinite(c["lat"]) and math.isfinite(c["lon"]) and abs(c["lat"])<=90 and abs(c["lon"])<=180,"Duplicate or invalid catalogue city")
        seen.add(cid)
        if c["country"]==country:valid.append({"city_id":cid,"name":c["name"],"country":country,"coordinate":[c["lon"],c["lat"]],"geonames_id":c.get("geonames_id"),"wikidata_id":c.get("wikidata_id"),"region":c.get("region")})
    coords={int(k):v for k,v in graph["junctions"].items()}
    # A regional extract is a fragment. Do not label cities outside its extent as disconnected globally.
    if not coords:return [],len(valid)
    minx=min(p[0] for p in coords.values())-.1;maxx=max(p[0] for p in coords.values())+.1
    miny=min(p[1] for p in coords.values())-.1;maxy=max(p[1] for p in coords.values())+.1
    regional=[c for c in valid if minx<=c["coordinate"][0]<=maxx and miny<=c["coordinate"][1]<=maxy]
    demand(len(regional)<=MAX_REGIONAL_CITIES,"Use smaller regional catalogue batches (500 cities maximum)")
    return nearest_nodes(regional,coords),len(valid)-len(regional)

def build_corridor(graph,route,a,b,index):
    source_nodes=[]
    for eid in route["edge_ids"]:
        edge=index[eid]
        demand(not source_nodes or source_nodes[-1]==edge["nodes"][0],"Discontinuous sourced road")
        source_nodes.extend(edge["nodes"] if not source_nodes else edge["nodes"][1:])
    points=simplify([graph["coordinates"][str(n)] for n in source_nodes])
    stops=stops_for_corridor(route_facilities(route,graph["edges"],graph["facility_candidates"],index),route["distance_m"])
    return {"from_city_id":a["city_id"],"to_city_id":b["city_id"],"from":a["name"],"to":b["name"],"from_road_node":route["from_road_node"],"to_road_node":route["to_road_node"],
            "road_anchor_distance_m":route["distance_m"],"anchor_offsets_m":[a["candidate_distance_m"],b["candidate_distance_m"]],
            "display_points":points,"source_edge_ids":route["edge_ids"],"selected_facilities":stops,
            "city_access_confirmed":False,"road_reviewed":False,"status":"candidate-only"}

def connectivity(cities,corridors):
    outgoing=collections.defaultdict(set);incoming=collections.defaultdict(set)
    for c in corridors:
        a,b=c["from_city_id"],c["to_city_id"];outgoing[a].add(b);incoming[b].add(a)
    def reach(start,adj):
        seen={start};todo=[start]
        while todo:
            for n in adj.get(todo.pop(),()):
                if n not in seen:seen.add(n);todo.append(n)
        return seen
    ids={c["city_id"] for c in cities};undirected={n:outgoing[n]|incoming[n] for n in ids}
    seen=set();groups=[]
    for n in sorted(ids):
        if n not in seen:
            part=reach(n,undirected);seen.update(part);groups.append(part)
    largest=max(groups,key=len,default=set())
    hub=min(largest) if largest else None
    roundtrip=reach(hub,outgoing)&reach(hub,incoming) if hub else set()
    gaps=[]
    for c in cities:
        cid=c["city_id"];why=[]
        if not outgoing[cid]:why.append("no-outgoing")
        if not incoming[cid]:why.append("no-incoming")
        if cid not in roundtrip:why.append("not-roundtrip-with-largest-component-anchor")
        if why:gaps.append({"city_id":cid,"name":c["name"],"gaps":why})
    return {"regional_cities":len(ids),"cities_with_any_candidate":sum(bool(undirected[n]) for n in ids),"cities_with_both_directions":sum(bool(outgoing[n] and incoming[n]) for n in ids),
            "weak_components":len(groups),"largest_component":len(largest),"roundtrip_at_largest_anchor":len(roundtrip),"coverage_gaps":gaps}

def connect(graph,catalogue):
    demand(graph.get("version")==1 and graph.get("status")=="candidate-only" and graph.get("world") in COUNTRIES,"Expected regional candidate source")
    catalogue=select_world(catalogue,graph["world"])
    cities,outside=catalog_region(graph,catalogue);by_city={c["city_id"]:c for c in cities}
    coords={int(k):v for k,v in graph["junctions"].items()}
    occupied=collections.defaultdict(list)
    for c in cities:
        if c["candidate_road_node"] is not None:occupied[c["candidate_road_node"]].append(c["city_id"])
    # Shared road anchors represent an unresolved attachment, not a fictional zero-length route.
    anchors={ids[0]:n for n,ids in occupied.items() if len(ids)==1}
    collision_ids={c for ids in occupied.values() if len(ids)>1 for c in ids}
    unresolved=[{"city_id":c["city_id"],"name":c["name"],"reason":"shared-road-anchor" if c["city_id"] in collision_ids else "no-nearby-retained-road-node"} for c in cities if c["city_id"] not in anchors]
    pairs=pair_candidates(coords,graph["edges"],anchors)
    index={e["id"]:e for e in graph["edges"]};prepared=search_index(graph["edges"],graph["turn_restrictions"]);corridors=[];held=[];attempts=0
    parent={c:c for c in anchors}
    def root(a):
        while parent[a]!=a:parent[a]=parent[parent[a]];a=parent[a]
        return a
    # Sparse spanning forest. Prioritize a verified candidate in each direction; no automatic reversals.
    deferred=[];degree=collections.Counter()
    for _,a,b in pairs:
        if root(a)==root(b):deferred.append((a,b));continue
        attempts+=1;added=[]
        for x,y in [(a,b),(b,a)]:
            route=shortest(coords,graph["edges"],graph["turn_restrictions"],anchors[x],anchors[y],prepared)
            if not route:
                held.append({"from_city_id":x,"to_city_id":y,"reason":"no-sourced-directed-road"});continue
            try:added.append(build_corridor(graph,route,by_city[x],by_city[y],index))
            except ValueError as exc:held.append({"from_city_id":x,"to_city_id":y,"reason":str(exc)})
        if added:
            corridors.extend(added);parent[root(a)]=root(b);degree[a]+=1;degree[b]+=1
    # One limited extra pass for cities with one-way access or no inbound/outbound. Cap at one extra pair per city.
    outgoing={c["from_city_id"] for c in corridors};incoming={c["to_city_id"] for c in corridors};extras=set()
    for a,b in deferred:
        if a in extras or b in extras or all(x in outgoing and x in incoming for x in (a,b)):continue
        attempts+=1;added=[]
        for x,y in [(a,b),(b,a)]:
            route=shortest(coords,graph["edges"],graph["turn_restrictions"],anchors[x],anchors[y],prepared)
            if not route:held.append({"from_city_id":x,"to_city_id":y,"reason":"no-sourced-directed-road"});continue
            try:added.append(build_corridor(graph,route,by_city[x],by_city[y],index))
            except ValueError as exc:held.append({"from_city_id":x,"to_city_id":y,"reason":str(exc)})
        if added:
            corridors.extend(added);extras.update((a,b));outgoing.update(c["from_city_id"] for c in added);incoming.update(c["to_city_id"] for c in added)
    audit=connectivity(cities,corridors)
    audit.update({"catalogue_total":len(catalogue["cities"]),"outside_regional_extent_same_country":outside,"unique_proposed_anchors":len(anchors),"unresolved_anchors":len(unresolved),"candidate_neighbor_pairs":len(pairs),"attempted_pairs":attempts,"directed_corridors":len(corridors),"selected_facility_records":sum(len(c["selected_facilities"]) for c in corridors),"confirmed_city_connections":0,"activated":0})
    return {"version":1,"status":"candidate-only","world":graph["world"],"country":graph["country"],"region":graph["region"],"source":graph["source"],"catalogue_kind":catalogue.get("kind","local-export"),"cities":cities,"corridors":corridors,"unresolved_anchors":unresolved,"held":held,"audit":audit}

if __name__=="__main__":
    try:
        p=argparse.ArgumentParser(description=__doc__);p.add_argument("graph",type=pathlib.Path);p.add_argument("catalogue",type=pathlib.Path);p.add_argument("--out",required=True,type=pathlib.Path);a=p.parse_args()
        demand(a.graph.is_file() and a.graph.stat().st_size<=512*1024*1024 and a.catalogue.is_file() and a.catalogue.stat().st_size<=20*1024*1024,"Bounded source and catalogue files required")
        demand(not a.out.exists(),"Use a new output file")
        pack=connect(json.loads(a.graph.read_text()),json.loads(a.catalogue.read_text()))
        with a.out.open("x",encoding="utf-8") as f:json.dump(pack,f,ensure_ascii=False,separators=(",",":"))
        print(json.dumps({k:pack[k] for k in ("world","region","catalogue_kind","audit")},indent=2,ensure_ascii=False))
    except Exception as e:print(str(e),file=sys.stderr);sys.exit(1)
