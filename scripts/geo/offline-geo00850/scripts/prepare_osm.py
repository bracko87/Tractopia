"""Offline, candidate-only OSM regional graph preparation. No network or DB writes."""
import argparse, collections, hashlib, heapq, json, math, pathlib, sys, tempfile
from datetime import datetime, timezone

MAIN = {"motorway", "motorway_link", "trunk", "trunk_link", "primary", "primary_link"}
CONNECTORS = {"secondary", "secondary_link", "tertiary", "tertiary_link", "unclassified", "residential", "service"}
ALLOW = {"yes", "designated", "permissive"}
DENY = {"no", "private", "destination", "delivery", "customers", "agricultural", "forestry", "emergency", "permit"}
ACCESS = ("hgv", "goods", "motor_vehicle", "vehicle", "access")
MAX_INPUT = 256 * 1024 * 1024
MAX_WAYS = 150_000
MAX_REFS = 2_000_000
MAX_FACILITIES = 100_000
MAX_CITIES = 50_000
COUNTRIES = {"eu": set("AL AD AT BE BA BG BY HR CY CZ DK EE FI FR DE GR HU IS IE IT XK LV LI LT LU MT MD MC ME NL MK NO PL PT RO RU SM RS SK SI ES SE CH TR UA GB VA".split()), "na": {"US", "CA", "MX"}}

# Regional input labels are a scope guard, not an authoritative boundary clip.
NA_REGIONS={
 "US":set("Alabama|Alaska|Arizona|Arkansas|California|Colorado|Connecticut|Delaware|District of Columbia|Florida|Georgia|Idaho|Illinois|Indiana|Iowa|Kansas|Kentucky|Louisiana|Maine|Maryland|Massachusetts|Michigan|Minnesota|Mississippi|Missouri|Montana|Nebraska|Nevada|New Hampshire|New Jersey|New Mexico|New York|North Carolina|North Dakota|Ohio|Oklahoma|Oregon|Pennsylvania|Rhode Island|South Carolina|South Dakota|Tennessee|Texas|Utah|Vermont|Virginia|Washington|West Virginia|Wisconsin|Wyoming".lower().split("|")),
 "CA":set("Alberta|British Columbia|Manitoba|New Brunswick|Newfoundland and Labrador|Northwest Territories|Nova Scotia|Nunavut|Ontario|Prince Edward Island|Quebec|Saskatchewan|Yukon".lower().split("|")),
 "MX":set("Baja California|Sonora|Chihuahua|Coahuila|Nuevo León|Nuevo Leon|Tamaulipas".lower().split("|"))
}
def region_allowed(world,country,region):
    return country in COUNTRIES.get(world,set()) and (world!="na" or region.lower().replace("-"," ").strip() in NA_REGIONS.get(country,set()))

def demand(ok, message):
    if not ok:
        raise ValueError(message)

def distance(a, b):
    x, y = map(math.radians, a)
    X, Y = map(math.radians, b)
    h = math.sin((Y-y)/2)**2 + math.cos(y)*math.cos(Y)*math.sin((X-x)/2)**2
    return 6371008.8 * 2 * math.asin(min(1, math.sqrt(max(0, h))))

def access(tags, direction=""):
    # More-specific vehicle access overrides generic access. Conditional and ambiguous tags are held elsewhere.
    # A specific directional value outranks the same key's undirected value.
    for key in ACCESS:
        for k in ([key+":"+direction, key] if direction else [key]):
            if k in tags:
                return tags[k] in ALLOW
    return True

def directions(tags):
    if any((k.endswith(":conditional") and k.split(":")[0] in (*ACCESS, "oneway", "maxweight", "maxheight", "maxwidth", "maxlength", "maxaxleload", "hazmat")) or
           k.split(":")[0] in ("maxweight", "maxweightrating", "maxheight", "maxwidth", "maxlength", "maxaxleload", "hazmat") for k in tags):
        return (), "conditional-or-vehicle-limit"
    if tags.get("construction") or tags.get("proposed") or tags.get("area") == "yes":
        return (), "not-operational-linear-way"
    value = next((tags[k] for k in ("oneway:hgv", "oneway:goods", "oneway:motor_vehicle", "oneway:vehicle", "oneway") if k in tags), None)
    if value is None:
        value = "yes" if tags.get("highway") in ("motorway", "motorway_link") or tags.get("junction") in ("roundabout", "circular") else "no"
    base = {"yes": (1,), "1": (1,), "true": (1,), "-1": (-1,), "no": (1,-1), "0": (1,-1), "false": (1,-1)}.get(value, ())
    if not base:
        return (), "unknown-oneway"
    ds = tuple(d for d in base if access(tags, "forward" if d == 1 else "backward"))
    return ds, None if ds else "access-not-cleared"

def facility_kind(t):
    if t.get("amenity") == "truck_stop" or t.get("service") == "truck_stop" or (t.get("amenity") == "parking" and t.get("parking") == "truck"):
        return "truck-stop"
    if t.get("highway") == "services":
        return "service-area"
    if t.get("highway") == "rest_area":
        return "rest-area"
    if t.get("amenity") == "fuel":
        return "fuel-station"
    if t.get("amenity") == "parking" and t.get("hgv") in ALLOW:
        return "truck-parking"
    return None

def facility(ref, tags, coords=None):
    kind = facility_kind(tags)
    if not kind:
        return None
    return {"osm_ref": ref, "kind": kind, "name": tags.get("name"), "coordinate": coords,
            "truck_access_tag": tags.get("hgv"), "overnight_tags": {k:v for k,v in tags.items() if "overnight" in k or k in ("parking:condition", "maxstay", "opening_hours")},
            "overnight_confirmed": False, "direction_confirmed": False, "review_required": True}

def read_extract(path, connectors, major_secondary=False, bounds=None, *, way_policy=None, disk_index_dir=None, road_ref_index=False, road_ref_feature_filter=False, connector_cells=None):
    def inside(p):
        return bounds is None or (bounds[0]<=p[0]<=bounds[2] and bounds[1]<=p[1]<=bounds[3])
    import osmium
    locs=None
    def node_xy(n):
        try:
            loc=locs.get(n.ref) if locs is not None else n.location
            return [loc.lon,loc.lat] if loc.valid() else None
        except KeyError:
            return None
    class Handler(osmium.SimpleHandler):
        def __init__(self):
            super().__init__()
            self.ways, self.coords, self.facilities, self.places = {}, {}, [], []
            self.blocked_nodes, self.turns, self.held_ways = set(), [], set()
            self.holds = collections.Counter()
            self.refs = 0
        def add_facility(self, f):
            if f:
                demand(len(self.facilities) < MAX_FACILITIES, "Facility limit; use a smaller regional extract")
                self.facilities.append(f)
        def node(self, n, features=True):
            t = dict(n.tags)
            if not t:
                return
            if (t.get("barrier") and t.get("hgv") not in ALLOW) or not access(t) or any(k.endswith(":conditional") or k.split(":")[0] in ("maxweight","maxweightrating","maxheight","maxwidth","maxlength","maxaxleload","hazmat") for k in t):
                self.blocked_nodes.add(n.id)
            if not features or not n.location.valid():
                return
            xy = [n.location.lon, n.location.lat]
            if not inside(xy):return
            self.add_facility(facility("n"+str(n.id), t, xy))
            if t.get("place") in ("city","town","village") and t.get("name"):
                demand(len(self.places) < MAX_CITIES, "Place limit; choose smaller extract")
                self.places.append({"osm_ref":"n"+str(n.id),"name":t["name"],"coordinate":xy,"place":t["place"]})
        def way(self, w):
            t = dict(w.tags)
            f = facility("w"+str(w.id), t)
            if f:
                self.add_facility(f)
            cls = t.get("highway")
            if cls not in MAIN and not (major_secondary and cls in ("secondary","secondary_link")) and not (cls in CONNECTORS and w.id in connectors):
                return
            ds, reason = directions(t) if way_policy is None else way_policy(w.id, t)
            if not ds:
                self.holds[reason] += 1
                return
            refs = [(n.ref, node_xy(n)) for n in w.nodes]
            if len(refs)<2 or any(xy is None for _,xy in refs) or any(a[0]==b[0] for a,b in zip(refs,refs[1:])):
                self.holds["incomplete-or-degenerate-way"] += 1
                return
            # Regional retry: keep eligible tertiary access only in bounded
            # target-area cells. Source directions and restrictions are unchanged.
            if connector_cells is not None and cls in ("tertiary","tertiary_link") and not any((math.floor(xy[0]/.05),math.floor(xy[1]/.05)) in connector_cells for _,xy in refs):
                return
            if bounds is not None and not all(inside(xy) for _,xy in refs):
                self.holds["outside-source-bounds"]+=1
                return
            if any(n in self.blocked_nodes for n,_ in refs):
                self.holds["barrier-or-restricted-node"] += 1
                return
            demand(len(self.ways)<MAX_WAYS and self.refs+len(refs)<=MAX_REFS, "Road limit; use a smaller regional extract")
            self.refs += len(refs)
            self.ways[w.id]=(cls,ds,[n for n,_ in refs])
            self.coords.update(refs)
        def relation(self, r):
            t=dict(r.tags)
            self.add_facility(facility("r"+str(r.id),t))
            if not t.get("type","").startswith("restriction"):
                return
            fw=[m.ref for m in r.members if m.type=="w" and m.role=="from"]
            tw=[m.ref for m in r.members if m.type=="w" and m.role=="to"]
            vn=[m.ref for m in r.members if m.type=="n" and m.role=="via"]
            allw=[m.ref for m in r.members if m.type=="w"]
            rule=t.get("restriction:hgv",t.get("restriction"))
            if len(fw)==len(tw)==len(vn)==1 and len(allw)==2 and len(r.members)==3 and rule and rule.startswith(("no_","only_")) and not any(k.endswith(":conditional") for k in t):
                self.turns.append((fw[0],vn[0],tw[0],rule))
            else:
                self.held_ways.update(allw)
                self.holds["unsupported-restriction-relation"]+=1
    h=Handler()
    # Read the source once; libosmium keeps a local node-location index.
    # Native prefilter only ways the handler could retain or use as a facility.
    # All tagged nodes and relations still pass the original checks, including unusual conditions.
    classes=MAIN|({"secondary","secondary_link"} if major_secondary else set())|(CONNECTORS if connectors else set())|{"services","rest_area"}
    tags=[("highway",cls) for cls in sorted(classes)]+[("amenity","truck_stop"),("amenity","parking"),("amenity","fuel"),("service","truck_stop")]
    way_filter=osmium.filter.TagFilter(*tags).enable_for(osmium.osm.WAY)
    if road_ref_index:
        # Scan only eligible road ways, then resolve only their actual referenced OSM nodes.
        # No all-node index, temporary disk index, synthetic coordinates or skipped tagged restrictions.
        ids=set()
        class Refs(osmium.SimpleHandler):
            def way(self,w):
                t=dict(w.tags);cls=t.get("highway")
                if cls not in MAIN and not (major_secondary and cls in ("secondary","secondary_link")) and not (cls in CONNECTORS and w.id in connectors):return
                ds,_=directions(t) if way_policy is None else way_policy(w.id,t)
                if ds:ids.update(n.ref for n in w.nodes)
        Refs().apply_file(str(path),locations=False,filters=[osmium.filter.EntityFilter(osmium.osm.WAY),way_filter])
        print("Road reference IDs:",len(ids),file=sys.stderr,flush=True)
        demand(len(ids)<=8_000_000,"Road reference limit; use a smaller source")
        locs=osmium.index.create_map("sparse_mem_array")
        id_filter=osmium.filter.IdFilter(ids)
        ids.clear()
        class Locations(osmium.SimpleHandler):
            def node(self,n):
                if n.location.valid():locs.set(n.id,n.location)
                if road_ref_feature_filter:h.node(n,features=False)
        Locations().apply_file(str(path),locations=False,filters=[osmium.filter.EntityFilter(osmium.osm.NODE),id_filter])
        del id_filter
        print("Exact road index bytes:",locs.used_memory(),file=sys.stderr,flush=True)
        filters=[osmium.filter.EmptyTagFilter(),way_filter]
        if road_ref_feature_filter:
            # Restrictions on every retained road reference were checked in the exact-location
            # pass. Elsewhere only node features that could be kept by facility()/place are needed.
            feature_filter=osmium.filter.TagFilter(("highway","services"),("highway","rest_area"),("amenity","truck_stop"),("amenity","fuel"),("amenity","parking"),("service","truck_stop"),("place","city"),("place","town"),("place","village")).enable_for(osmium.osm.NODE)
            filters.append(feature_filter)
        h.apply_file(str(path),locations=False,filters=filters)
        locs.clear()
    elif disk_index_dir is None:
        h.apply_file(str(path),locations=True,idx="flex_mem",filters=[osmium.filter.EmptyTagFilter(),way_filter])
    else:
        # Temporary local index: exact same OSM node locations, paged to disk instead of retained in RAM.
        with tempfile.TemporaryDirectory(prefix="osm-index-",dir=disk_index_dir) as d:
            h.apply_file(str(path),locations=True,idx="sparse_file_array,"+str(pathlib.Path(d)/"locations"),filters=[osmium.filter.EmptyTagFilter(),way_filter])
    for w in h.held_ways:
        if h.ways.pop(w,None):
            h.holds["way-held-for-restriction"]+=1
    return h

def segment_distance(refs, coords):
    return sum(distance(coords[a],coords[b]) for a,b in zip(refs,refs[1:]))

def compact(ways, coords, extra_nodes=(), turns=()):
    # Essential junctions are shared OSM node IDs, never geometric intersections.
    # Keep endpoints, loops, anchors and restriction via nodes. Parallel edges remain distinct.
    counts=collections.Counter(n for _,_,refs in ways.values() for n in refs)
    keep={n for n,c in counts.items() if c>1}|set(extra_nodes)|{n for _,n,_,_ in turns}
    for _,_,refs in ways.values():
        keep.update((refs[0],refs[-1]))
        if refs[0]==refs[-1] and len(refs)>2:
            keep.add(refs[len(refs)//2])
    edges=[]
    for wid,(cls,ds,refs) in sorted(ways.items()):
        start=0
        for end in range(1,len(refs)):
            if refs[end] not in keep:
                continue
            path=refs[start:end+1]; start=end
            meters=round(segment_distance(path,coords))
            if path[0]==path[-1] or meters<=0:
                continue
            for d in ds:
                shape=path if d==1 else path[::-1]
                edges.append({"id":f"{wid}:{end}:{d}","way":wid,"from":shape[0],"to":shape[-1],"class":cls,"distance_m":meters,"nodes":shape})
    used={e[k] for e in edges for k in ("from","to")}
    return {n:coords[n] for n in sorted(used)},edges

def nearest_nodes(items, coords, radius=2500):
    # Local spatial hash; no synthetic road link is ever made.
    size=.025
    cells=collections.defaultdict(list)
    for n,(x,y) in coords.items():
        cells[(math.floor(x/size),math.floor(y/size))].append(n)
    out=[]
    for item in items:
        p=item.get("coordinate")
        if not p:
            out.append({**item,"candidate_road_node":None,"candidate_distance_m":None})
            continue
        x,y=p
        ry=math.ceil(radius/(111000*size))+1
        rx=math.ceil(radius/(111000*size*max(.05,math.cos(math.radians(y)))))+1
        cx,cy=math.floor(x/size),math.floor(y/size)
        best=(radius+1,None)
        for i in range(cx-rx,cx+rx+1):
            for j in range(cy-ry,cy+ry+1):
                for n in cells.get((i,j),()):
                    d=distance(p,coords[n])
                    if d<best[0] or (d==best[0] and (best[1] is None or n<best[1])):
                        best=(d,n)
        out.append({**item,"candidate_road_node":best[1] if best[0]<=radius else None,"candidate_distance_m":round(best[0]) if best[0]<=radius else None,"access_verified":False})
    return out

def search_index(edges, turns):
    adj=collections.defaultdict(list); rules=collections.defaultdict(list)
    for e in edges:
        adj[e["from"]].append(e)
    for fw,n,tw,r in turns:
        rules[(n,fw)].append((tw,r))
    return adj,rules

def shortest(nodes, edges, turns, start, end, prepared=None):
    if start==end or start not in nodes or end not in nodes:
        return None
    adj,rules=prepared if prepared is not None else search_index(edges,turns)
    # Keep incoming way state so restrictions at shared junctions are respected.
    origin=(start,0); scores={origin:0}; prev={}; q=[(0,start,0)]
    while q:
        d,node,incoming=heapq.heappop(q); state=(node,incoming)
        if scores.get(state)!=d:
            continue
        if node==end:
            path=[]
            while state!=origin:
                state,e=prev[state];path.append(e)
            return {"distance_m":d,"edge_ids":[e["id"] for e in reversed(path)],"from_road_node":start,"to_road_node":end}
        for e in adj[node]:
            if any((r.startswith("no_") and e["way"]==tw) or (r.startswith("only_") and e["way"]!=tw) for tw,r in rules[(node,incoming)]):
                continue
            nxt=(e["to"],e["way"]); nd=d+e["distance_m"]
            if nd<scores.get(nxt,math.inf):
                scores[nxt]=nd;prev[nxt]=(state,e);heapq.heappush(q,(nd,*nxt))
    return None

def audit(nodes, edges):
    adj=collections.defaultdict(set); out=collections.Counter(); inc=collections.Counter()
    for e in edges:
        a,b=e["from"],e["to"];adj[a].add(b);adj[b].add(a);out[a]+=1;inc[b]+=1
    seen=set();sizes=[]
    for a in nodes:
        if a in seen:continue
        stack=[a];seen.add(a);size=0
        while stack:
            n=stack.pop();size+=1
            for b in adj[n]:
                if b not in seen:seen.add(b);stack.append(b)
        sizes.append(size)
    return {"junction_nodes":len(nodes),"directed_edges":len(edges),"weak_components":len(sizes),"largest_component":max(sizes,default=0),"no_outgoing":sum(not out[n] for n in nodes),"no_incoming":sum(not inc[n] for n in nodes)}

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source",required=True,type=pathlib.Path)
    parser.add_argument("--source-url",required=True)
    parser.add_argument("--world",required=True,choices=["eu","na"])
    parser.add_argument("--country",required=True)
    parser.add_argument("--region",required=True)
    parser.add_argument("--out",required=True,type=pathlib.Path)
    parser.add_argument("--catalogue",type=pathlib.Path,help="Local approved city export: {world,cities:[id,name,country,lat,lon]}")
    parser.add_argument("--connectors",type=pathlib.Path,help="Owner-selected real OSM connector way IDs, JSON array")
    parser.add_argument("--major-secondary",action="store_true",help="Allow secondary through-road source geometry offline; final network stays sparse and candidate-only")
    parser.add_argument("--bounds",nargs=4,type=float,metavar=("WEST","SOUTH","EAST","NORTH"),help="Bound offline source preparation; not an administrative boundary")
    parser.add_argument("--source-plan-batch",action="store_true",help="Permit bounded extract preparation up to 1200 MiB; offline only")
    parser.add_argument("--road-ref-feature-filter",action="store_true",help="With exact road index, skip unrelated tagged nodes after checking all road-reference restrictions")
    parser.add_argument("--road-ref-index",action="store_true",help="Index exact eligible road node references only")
    parser.add_argument("--disk-index-dir",type=pathlib.Path,help="Local temporary directory for memory-efficient exact node locations")
    parser.add_argument("--route",nargs=2,metavar=("PLACE_A","PLACE_B"),help="Rehearse between proposed road anchors, not city-centre routes")
    args=parser.parse_args()
    mexico_border=args.world=="na" and args.country=="MX" and args.region=="Mexico border states" and args.bounds is not None
    demand(region_allowed(args.world,args.country,args.region) or mexico_border,"Region does not belong to selected game world; check approved geographical coverage")
    if args.bounds is not None:
        w,s,e,n=args.bounds
        demand(-180<=w<e<=180 and -90<=s<n<=90 and e-w<=30 and n-s<=20,"Invalid or oversized source bounds")
    demand(not args.source_plan_batch or args.bounds is not None,"Source-plan batches require an explicit bounded envelope")
    limit=1200*1024*1024 if args.source_plan_batch else 768*1024*1024 if mexico_border else MAX_INPUT
    demand(args.source.is_file() and 0<args.source.stat().st_size<=limit,"Use a bounded regional source file")
    demand(args.source_url.startswith("https://download.geofabrik.de/"),"Explicit Geofabrik source URL required")
    demand(args.out.resolve()!=args.source.resolve() and not args.out.exists(),"Use a new separate output path")
    connectors=set(json.loads(args.connectors.read_text())) if args.connectors else set()
    demand(len(connectors)<=MAX_WAYS and all(type(x)==int and x>0 for x in connectors),"Invalid connector way IDs")
    import osmium
    reader=osmium.io.Reader(str(args.source))
    try: stamp=reader.header().get("osmosis_replication_timestamp")
    finally: reader.close()
    with args.source.open("rb") as f: digest=hashlib.file_digest(f,"sha256").hexdigest()
    h=read_extract(args.source,connectors,args.major_secondary,args.bounds,disk_index_dir=args.disk_index_dir,road_ref_index=args.road_ref_index,road_ref_feature_filter=args.road_ref_feature_filter)
    # Geofabrik extracts can extend across borders. No country membership or city connection is asserted by an extract name.
    used_coords={n:h.coords[n] for _,_,refs in h.ways.values() for n in refs}
    places=nearest_nodes(h.places,used_coords) if not args.catalogue or args.route else []
    cities=[]
    if args.catalogue:
        c=json.loads(args.catalogue.read_text())
        demand(c.get("world")==args.world and isinstance(c.get("cities"),list) and len(c["cities"])<=MAX_CITIES,"Invalid or cross-world city catalogue")
        seen=set();selected=[]
        for x in c["cities"]:
            demand(str(x["id"]) not in seen and x["country"] in COUNTRIES[args.world] and math.isfinite(x["lat"]) and math.isfinite(x["lon"]) and abs(x["lat"])<=90 and abs(x["lon"])<=180,"Invalid or duplicate catalogue city")
            seen.add(str(x["id"]))
            if x["country"]==args.country:selected.append({"city_id":str(x["id"]),"name":x["name"],"country":x["country"],"coordinate":[x["lon"],x["lat"]]})
        cities=nearest_nodes(selected,used_coords)
    facilities=nearest_nodes(h.facilities,used_coords)
    for f in facilities:
        f["exact_road_node"]=int(f["osm_ref"][1:]) if f["osm_ref"].startswith("n") and int(f["osm_ref"][1:]) in used_coords else None
    extra={x["candidate_road_node"] for x in places+cities+facilities if x["candidate_road_node"] is not None}
    nodes,edges=compact(h.ways,h.coords,extra,h.turns)
    report=audit(nodes,edges)
    report.update({"source_road_vertices":len(used_coords),"source_road_ways":len(h.ways),"facility_candidates":len(facilities),"facility_types":dict(collections.Counter(f["kind"] for f in facilities)),"facilities_with_proposed_road_anchor":sum(f["candidate_road_node"] is not None for f in facilities),"overnight_confirmed":0,"place_candidates":len(places),"catalogue_provided":bool(args.catalogue),"major_secondary":args.major_secondary,"source_bounds":args.bounds,"catalogue_city_candidates":len(cities),"catalogue_with_proposed_anchor":sum(c["candidate_road_node"] is not None for c in cities),"catalogue_confirmed_connections":0,"hold_counts":dict(h.holds),"simple_turn_restrictions":len(h.turns)})
    route=None
    if args.route:
        endpoints=[]
        for name in args.route:
            m=[p for p in places if p["name"].casefold()==name.casefold() and p["candidate_road_node"] is not None]
            demand(len(m)==1,"Place must have exactly one proposed road anchor: "+name)
            endpoints.append(m[0])
        route={"proposed_places":[x["name"] for x in endpoints],"anchor_offsets_m":[x["candidate_distance_m"] for x in endpoints],
               "road_anchor_route":shortest(nodes,edges,h.turns,endpoints[0]["candidate_road_node"],endpoints[1]["candidate_road_node"]),"city_access_confirmed":False}
    result={"version":1,"status":"candidate-only","world":args.world,"country":args.country,"region":args.region,"source":{"url":args.source_url,"sha256":digest,"bytes":args.source.stat().st_size,"snapshot":stamp,"attribution":"© OpenStreetMap contributors","licence":"ODbL 1.0","terms":"https://www.openstreetmap.org/copyright","retrieved_processing_time_utc":datetime.now(timezone.utc).isoformat()},"audit":report,"route_rehearsal":route,"junctions":nodes,"edges":edges,"coordinates":used_coords,"turn_restrictions":h.turns,"catalogue_cities":cities,"place_candidates":places,"facility_candidates":facilities}
    with args.out.open("x", encoding="utf-8") as f:json.dump(result,f,separators=(",",":"),ensure_ascii=False)
    print(json.dumps({k:result[k] for k in ("world","country","region","source","audit","route_rehearsal")},indent=2,ensure_ascii=False))

if __name__=="__main__":
    try:main()
    except Exception as e:print(str(e),file=sys.stderr);sys.exit(1)
