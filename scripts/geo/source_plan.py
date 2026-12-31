"""Plan missing-city source batches from official Geofabrik extract polygons (offline).
A polygon match is source availability only, never a road or a permission.
"""
import argparse, collections, hashlib, json, pathlib
from actual_catalogue import normalize
from prepare_osm import demand

def in_ring(x,y,ring):
    inside=False
    for a,b in zip(ring,ring[1:]+ring[:1]):
        ax,ay=a;bx,by=b
        # Boundary belongs to the extract; exact source coverage is reviewed separately.
        cross=(x-ax)*(by-ay)-(y-ay)*(bx-ax)
        if abs(cross)<1e-10 and min(ax,bx)-1e-10<=x<=max(ax,bx)+1e-10 and min(ay,by)-1e-10<=y<=max(ay,by)+1e-10:return True
        if (ay>y)!=(by>y) and x<(bx-ax)*(y-ay)/(by-ay)+ax:inside=not inside
    return inside

def ring_area(ring):
    return abs(sum(a[0]*b[1]-b[0]*a[1] for a,b in zip(ring,ring[1:]+ring[:1])))/2

def extract_index(index):
    features=index["features"];byid={f["properties"]["id"]:f for f in features}
    demand(len(byid)==len(features),"Duplicate source index IDs")
    out={"eu":[],"na":[]}
    for f in features:
        prop=f["properties"];fid=prop["id"];url=prop.get("urls",{}).get("pbf")
        if not url or not url.startswith("https://download.geofabrik.de/"):continue
        parent=fid;seen=set()
        while byid.get(parent,{}).get("properties",{}).get("parent"):
            demand(parent not in seen,"Cyclic source index");seen.add(parent);parent=byid[parent]["properties"]["parent"]
        world="eu" if parent in ("europe","russia") else "na" if parent=="north-america" else None
        if world is None or fid in ("europe","north-america","russia"):continue
        g=f["geometry"];polys=g["coordinates"] if g["type"]=="MultiPolygon" else [g["coordinates"]] if g["type"]=="Polygon" else []
        parts=[]
        for poly in polys:
            if not poly or len(poly[0])<4:continue
            ring=poly[0];xs=[x for x,y in ring];ys=[y for x,y in ring]
            # Do not infer coverage from a dateline-wrapping polygon.
            if any(abs(a[0]-b[0])>180 for a,b in zip(ring,ring[1:])):continue
            parts.append(((min(xs),min(ys),max(xs),max(ys)),poly))
        if not parts:continue
        size=sum(max(0,ring_area(poly[0])-sum(ring_area(h) for h in poly[1:])) for _,poly in parts)
        out[world].append((size,fid,url,parts))
    return {w:sorted(v,key=lambda a:(a[0],a[1])) for w,v in out.items()}

def choose(x,y,entries):
    for _,ident,url,parts in entries:
        for (minx,miny,maxx,maxy),poly in parts:
            if minx<=x<=maxx and miny<=y<=maxy and in_ring(x,y,poly[0]) and not any(in_ring(x,y,h) for h in poly[1:]):
                return ident,url
    return None

def plan(catalogue,gaps,index,processed):
    entries=extract_index(index);reasons={(c["world"],c["city_id"]):c.get("reason","connection-review-pending") for c in gaps};wanted=set(reasons);groups={};unmatched=[]
    demand(len(wanted)==len(gaps),"Duplicate city gap")
    for w in catalogue["worlds"]:
        world=w["world"]
        for c in w["cities"]:
            k=(world,c["id"])
            if k not in wanted:continue
            wanted.remove(k);source=choose(c["lon"],c["lat"],entries[world])
            if not source:unmatched.append({"world":world,"city_id":c["id"],"region":c["region"]});continue
            ident,url=source;key=(world,ident)
            basename=url.split("/")[-1]
            group=groups.setdefault(key,{"world":world,"source_id":ident,"source_url":url,"source_previously_prepared":(world,basename) in processed,"city_ids":[],"source_coverage_pending_cities":0,"connection_review_pending_cities":0})
            group["city_ids"].append(c["id"])
            field="source_coverage_pending_cities" if reasons[k]=="source-coverage-pending" else "connection_review_pending_cities"
            group[field]+=1
    demand(not wanted,"Gap contains unknown catalogue city")
    result=sorted(groups.values(),key=lambda g:(g["source_previously_prepared"],-len(g["city_ids"]),g["world"],g["source_id"]))
    return {"status":"source-plan-only","matched_cities":sum(len(g["city_ids"]) for g in result),"unmatched_cities":len(unmatched),"sources":[{**g,"pending_cities":len(g["city_ids"])} for g in result],"unmatched":unmatched}

def main():
    q=argparse.ArgumentParser(description=__doc__);q.add_argument("export",type=pathlib.Path);q.add_argument("gaps",type=pathlib.Path);q.add_argument("index",type=pathlib.Path);q.add_argument("--packs",type=pathlib.Path,required=True);q.add_argument("--out",type=pathlib.Path,required=True);a=q.parse_args()
    rd=lambda p:json.loads(p.read_text(encoding="utf-8-sig"))
    cat,_=normalize(rd(a.export));processed=set()
    for f in a.packs.glob("*-actual-corridors.json"):
        p=rd(f);s=p["source"]
        for src in s.get("sources",[s]):
            if src.get("url"):processed.add((p["world"],src["url"].split("/")[-1]))
    report=plan(cat,rd(a.gaps),rd(a.index),processed);report["index_sha256"]=hashlib.sha256(a.index.read_bytes()).hexdigest();report["index_url"]="https://download.geofabrik.de/index-v1.json"
    with a.out.open("x",encoding="utf-8") as f:json.dump(report,f,ensure_ascii=False,separators=(",",":"))
    print(json.dumps({k:v for k,v in report.items() if k not in ("sources","unmatched")},indent=2))
if __name__=="__main__":main()
