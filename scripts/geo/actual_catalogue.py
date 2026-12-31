"""Validate the full local city export; prepare candidate-only connections, never activate cities."""
import argparse, collections, hashlib, json, math, pathlib, sys
from prepare_osm import COUNTRIES, demand, distance
from connect_catalogue import connect, connectivity

def normalize(rows):
    demand(isinstance(rows,list) and 0<len(rows)<=50000,"Expected nonempty full city export (maximum 50,000)")
    worlds={w:{"world":w,"kind":"local-diagnostic-inactive-candidates","cities":[]} for w in COUNTRIES}
    seen=set(); source_ids=set(); status=collections.Counter()
    for r in rows:
        w=r["world_id"]; country=r["iso2"]; cid=str(r["id"])
        demand(w in worlds and country in COUNTRIES[w] and type(r["id"]) is int and r["id"]>0 and cid not in seen,"Invalid or duplicate city identity")
        demand(isinstance(r["name"],str) and r["name"].strip() and isinstance(r["source_code"],str) and r["source_code"].startswith(country+"."),"Invalid city name or region")
        lat,lon=float(r["latitude"]),float(r["longitude"])
        demand(math.isfinite(lat) and math.isfinite(lon) and abs(lat)<=90 and abs(lon)<=180,"Invalid coordinates")
        demand(type(r["active"]) is bool and (not r["active"] or r["verified_at"] is not None),"Invalid activation state")
        refs=[(k,str(r[k])) for k in ("geonames_id","wikidata_id") if r.get(k)]
        demand(refs and not any(x in source_ids for x in refs),"Missing or duplicate source identity")
        seen.add(cid);source_ids.update(refs)
        status[(w,"total")]+=1
        if r["active"]:status[(w,"active")]+=1
        if r["verified_at"] is not None:status[(w,"verified")]+=1
        if r["coverage_status"] not in ("included","partial"):
            status[(w,"excluded_or_pending")]+=1;continue
        worlds[w]["cities"].append({"id":cid,"name":r["name"],"country":country,"region":r["source_code"],
            "lat":lat,"lon":lon,"geonames_id":str(r["geonames_id"]) if r.get("geonames_id") else None,"wikidata_id":r.get("wikidata_id"),
            "active":r["active"],"verified":r["verified_at"] is not None,"coverage":r["coverage_status"]})
    return {"version":1,"worlds":list(worlds.values())}, {w:{k:status[(w,k)] for k in ("total","active","verified","excluded_or_pending")} for w in worlds}

def verify_pack(graph,pack):
    """Independently replay stored segment IDs, lengths, turn restrictions and stop limits."""
    from simplify_corridors import MAX_POINTS, MIN_GAP_M, SPACING_M
    edges={e["id"]:e for e in graph["edges"]}
    rules=collections.defaultdict(list)
    for fw,n,tw,r in graph["turn_restrictions"]:rules[(n,fw)].append((tw,r))
    for c in pack["corridors"]:
        node=c["from_road_node"];way=0;length=0
        for eid in c["source_edge_ids"]:
            e=edges[eid]
            demand(e["from"]==node and e["distance_m"]>0,"Discontinuous or invalid stored road")
            demand(not any((r.startswith("no_") and e["way"]==tw) or (r.startswith("only_") and e["way"]!=tw) for tw,r in rules[(node,way)]),"Stored route violates source turn")
            node=e["to"];way=e["way"];length+=e["distance_m"]
        demand(node==c["to_road_node"] and length==c["road_anchor_distance_m"] and length>0,"Stored road distance or endpoint mismatch")
        points=c["display_points"]
        demand(2<=len(points)<=MAX_POINTS and points[0]==graph["coordinates"][str(c["from_road_node"])] and points[-1]==graph["coordinates"][str(node)],"Display geometry endpoint/budget mismatch")
        stops=c["selected_facilities"]; offsets=sorted(f["road_anchor_offset_m"] for f in stops)
        demand(len(stops)<=max(1,math.ceil(length/SPACING_M)) and all(0<=x<=length for x in offsets) and all(b-a>=MIN_GAP_M for a,b in zip(offsets,offsets[1:])),"Stop budget or spacing mismatch")
        demand(all(not f["overnight_confirmed"] and not f["access_confirmed"] and not f["direction_confirmed"] for f in stops),"Unreviewed stop must remain held")
    return len(pack["corridors"])

def summarize(catalogue,packs,status, gap_report=None):
    worlds={}
    for world in catalogue["worlds"]:
        w=world["world"]; cities=[{"city_id":c["id"],"name":c["name"]} for c in world["cities"]]
        ids={c["city_id"] for c in cities}; seen=set(); pairs={}; conflicts=set(); examined=set(); anchors=set()
        for p in packs:
            if p["world"]!=w:continue
            demand(p["status"]=="candidate-only" and p["catalogue_kind"]==world["kind"],"Not an actual catalogue candidate pack")
            local={c["city_id"] for c in p["cities"]}
            demand(local<=ids,"Unknown or cross-world candidate city")
            examined.update(local);anchors.update(c["city_id"] for c in p["cities"] if c.get("candidate_road_node") is not None)
            for c in p["corridors"]:
                a,b=c["from_city_id"],c["to_city_id"]
                demand(a!=b and a in local and b in local and c["status"]=="candidate-only" and c["road_reviewed"] is False and c["city_access_confirmed"] is False and c["road_anchor_distance_m"]>0,"Invalid candidate corridor")
                key=(a,b)
                if key in seen:conflicts.add(key)
                seen.add(key);pairs[key]=c
        # Overlap implies endpoint/source reconciliation, not arbitrary selection.
        corridors=[c for k,c in pairs.items() if k not in conflicts]
        result=connectivity(cities,corridors);result.pop("coverage_gaps")
        result["catalogue_cities"]=result.pop("regional_cities")
        linked={c[k] for c in corridors for k in ("from_city_id","to_city_id")}
        regions=collections.defaultdict(collections.Counter)
        for c in world["cities"]:
            cid=c["id"]; r=regions[c["region"]];r["cities"]+=1
            r["examined"]+=cid in examined;r["linked_candidates"]+=cid in linked
            if gap_report is not None and cid not in linked:
                gap_report.append({"world":w,"city_id":cid,"name":c["name"],"country":c["country"],"region":c["region"],"reason":"source-coverage-pending" if cid not in examined else "anchor-or-directed-road-pending"})
        result.update(status[w]);result.update({"examined_in_source_extent":len(examined),"nearby_road_anchors":len(anchors),"directed_candidate_corridors":len(corridors),"overlap_directions_held":len(conflicts),"unexamined_cities":len(ids-examined),"confirmed_city_connections":0,"activated":0,"regions":dict(sorted(regions.items()))})
        worlds[w]=result
    return worlds

def match_published(catalogue, documents):
    """Match earlier published route extents to real source IDs; never treat them as measured city routes."""
    byid={(w["world"],c["geonames_id"]):c for w in catalogue["worlds"] for c in w["cities"] if c["geonames_id"]}
    links=[]
    for doc in documents:
        for group in doc["groups"]:
            matched={}
            for a in group["cities"]:
                c=byid.get((a["world"],str(a["geonames_id"])))
                if c and c["country"]==a["country"] and c["region"]==a["region"] and distance([c["lon"],c["lat"]],[a["lon"],a["lat"]])<=1000:
                    matched[str(a["geonames_id"])]=c
            for r in group["corridors"]:
                a=matched.get(str(r["from_geonames_id"]));b=matched.get(str(r["to_geonames_id"]))
                if a and b:links.append({"world":r["world"],"from_city_id":a["id"],"to_city_id":b["id"],"from":a["name"],"to":b["name"],"published_distance":r["published_distance"],"published_unit":r["published_unit"],"scope":r["scope"],"source_record_ref":r["source_record_ref"],"evidence_url":r["evidence_url"],"source":group["source"],"status":"identity-matched-scope-held"})
    return links

def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("export",type=pathlib.Path);p.add_argument("--out",required=True,type=pathlib.Path);p.add_argument("--graph",nargs="*",type=pathlib.Path,default=[]);p.add_argument("--published",nargs="*",type=pathlib.Path,default=[]);a=p.parse_args()
    demand(a.export.stat().st_size<=20*1024*1024,"Export too large")
    cat,status=normalize(json.loads(a.export.read_text(encoding="utf-8-sig")));a.out.mkdir(parents=True,exist_ok=False)
    for w in cat["worlds"]:
        (a.out/(w["world"]+"-catalogue.json")).write_text(json.dumps(w,ensure_ascii=False))
    packs=[]; replayed=0
    for f in a.graph:
        demand(f.stat().st_size<=512*1024*1024,"Source too large")
        graph=json.loads(f.read_text());pack=connect(graph,cat);replayed+=verify_pack(graph,pack);packs.append(pack)
        out=a.out/(f.stem+"-actual-corridors.json")
        with out.open("x",encoding="utf-8") as file:json.dump(pack,file,ensure_ascii=False,separators=(",",":"))
        print(f"{pack['region']}: {len(pack['corridors'])} directed candidates replayed",file=sys.stderr,flush=True)
    refs=match_published(cat,[json.loads(f.read_text()) for f in a.published])
    (a.out/"published-scope-held.json").write_text(json.dumps(refs,ensure_ascii=False,indent=2))
    gaps=[]
    report={"version":1,"status":"candidate-only","catalogue_sha256":hashlib.sha256(a.export.read_bytes()).hexdigest(),"worlds":summarize(cat,packs,status,gaps),"regions_processed":[{"world":p["world"],"region":p["region"],"cities":p["audit"]["regional_cities"],"corridors":p["audit"]["directed_corridors"],"facilities":p["audit"]["selected_facility_records"]} for p in packs],"published_scope_held":len(refs),"replayed_candidate_corridors":replayed,"notes":"All source gaps remain pending. No runtime database changes or city activation."}
    (a.out/"audit.json").write_text(json.dumps(report,indent=2,ensure_ascii=False))
    (a.out/"unconnected-city-gaps.json").write_text(json.dumps(gaps,ensure_ascii=False,separators=(",",":")))
    print(json.dumps({**report,"worlds":{w:{k:v for k,v in x.items() if k!="regions"} for w,x in report["worlds"].items()}},indent=2,ensure_ascii=False))
if __name__=="__main__":main()
