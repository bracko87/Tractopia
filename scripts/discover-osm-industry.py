import argparse, hashlib, json, pathlib, datetime, urllib.request, math
import osmium

p=argparse.ArgumentParser()
p.add_argument("--download",action="store_true")
a=p.parse_args()
archive=pathlib.Path.home()/"Tractopia-GeoArchive"
archive.mkdir(exist_ok=True)
url="https://download.geofabrik.de/europe/germany/hamburg-latest.osm.pbf"
file=archive/"hamburg-latest.osm.pbf"
if a.download:
    temp=file.with_suffix(".part")
    req=urllib.request.Request(url,headers={"User-Agent":"TractopiaGeographyPilot/1.0"})
    with urllib.request.urlopen(req,timeout=120) as response,temp.open("wb") as out:
        while chunk:=response.read(1024*1024): out.write(chunk)
    temp.replace(file)
if not file.exists(): raise SystemExit("Run with --download first")
with file.open("rb") as f: digest=hashlib.file_digest(f,"sha256").hexdigest()
snapshot=archive/(digest+"-hamburg.osm.pbf")
if not snapshot.exists():
    import shutil
    shutil.copyfile(file,snapshot)
items={}
def classify(t):
    if t.get("man_made")=="works": return "factory"
    if t.get("landuse")=="quarry": return "quarry"
    if t.get("industrial") in ("mine","mining"): return "mine"
    if t.get("industrial")=="refinery": return "refinery"
    if t.get("building")=="warehouse": return "warehouse"
    if t.get("industrial")=="port" or t.get("harbour")=="yes": return "port_candidate"
    if t.get("railway")=="freight_terminal": return "freight_terminal"
    if t.get("landuse")=="industrial": return "industrial_area_candidate"
    return None
def record(kind,ident,t,lat,lon,method):
    category=classify(t)
    if not category or not (-90<=lat<=90 and -180<=lon<=180): return
    key=f"{kind}/{ident}"
    items[key]={"source_id":key,"source_url":"https://www.openstreetmap.org/"+key,"name":t.get("name"),"category":category,"latitude":lat,"longitude":lon,"coordinate_method":method,"tags":dict(t),"verified":False}
class Handler(osmium.SimpleHandler):
    def node(self,n):
        if classify(n.tags) and n.location.valid(): record("node",n.id,n.tags,n.location.lat,n.location.lon,"node")
    def way(self,w):
        if not classify(w.tags): return
        coords=[(n.location.lat,n.location.lon) for n in w.nodes if n.location.valid()]
        if coords:
            record("way",w.id,w.tags,sum(c[0] for c in coords)/len(coords),sum(c[1] for c in coords)/len(coords),"approximate_vertex_mean")
Handler().apply_file(str(snapshot),locations=True)
from collections import Counter
report={"source":url,"license":"ODbL 1.0","attribution":"© OpenStreetMap contributors; extract by Geofabrik","sha256":digest,"retrieved_or_processed_at":datetime.datetime.now(datetime.timezone.utc).isoformat(),"limitations":["Relations not processed","Way coordinates approximate","Candidates not verified or deduplicated across object types","No database writes"],"counts":dict(Counter(i["category"] for i in items.values())),"items":list(items.values())}
path=archive/(digest+"-hamburg-industrial-discovery.json")
path.write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding="utf-8")
print(json.dumps({"total":len(items),"counts":report["counts"],"sha256":digest,"report":str(path)},indent=2))
if not items: raise SystemExit("No candidates found")
