"""Choose balanced, bounded offline batches from the real source-plan gap list."""
import argparse, csv, json, pathlib, collections
from actual_catalogue import normalize
from prepare_osm import demand, region_allowed
MiB=1024**2
def label_for(country,source,url):
    if country=="US":
        part=url.split("/us/",1)[-1].split("/")[0].replace("-latest.osm.pbf","")
        # State extracts can have nested subregion directories.
        return part.replace("-"," ").title()
    if country=="CA":
        part=url.split("/canada/",1)[-1].split("/")[0].replace("-latest.osm.pbf","")
        return part.replace("-"," ").title()
    return source.replace("-"," ").title()
def select_batches(catalogue,plan,sizes,budget=4300*MiB,maximum=12,max_source_bytes=768*MiB):
    demand(0<budget<=8*1024*MiB and 1<=maximum<=40 and 0<max_source_bytes<=768*MiB,"Invalid offline batch budget")
    cities={(w["world"],c["id"]):c for w in catalogue["worlds"] for c in w["cities"]}
    known={(r[0],r[1]):r for r in sizes}
    choices={"eu":[],"na":[]};held=[]
    for group in plan["sources"]:
        w=group["world"];sid=group["source_id"];url=group["source_url"];ids=group["city_ids"]
        if group["source_previously_prepared"]:continue
        row=known.get((w,sid))
        if not row:continue
        demand(row[4]==url and int(row[2])==len(ids),"Source size/plan identity mismatch")
        if not row[3].isdigit() or not 0<int(row[3])<=max_source_bytes:
            held.append({"world":w,"source_id":sid,"reason":"unknown-or-oversized-source","pending_cities":len(ids)});continue
        bycountry=collections.defaultdict(list)
        for cid in ids:bycountry[cities[(w,cid)]["country"]].append(cities[(w,cid)])
        country,selected=max(bycountry.items(),key=lambda x:(len(x[1]),x[0]))
        region=label_for(country,sid,url)
        if not region_allowed(w,country,region):
            held.append({"world":w,"source_id":sid,"reason":"unmatched-region-label","pending_cities":len(ids)});continue
        xs=[c["lon"] for c in selected];ys=[c["lat"] for c in selected]
        bounds=[max(-180,min(xs)-.65),max(-90,min(ys)-.65),min(180,max(xs)+.65),min(90,max(ys)+.65)]
        if bounds[2]-bounds[0]>30 or bounds[3]-bounds[1]>20:
            held.append({"world":w,"source_id":sid,"reason":"needs-smaller-source-envelope","pending_cities":len(ids)});continue
        size=int(row[3]);score=len(selected)**1.25/size
        choices[w].append((score,{"world":w,"source_id":sid,"country":country,"region":region,"url":url,"source_bytes":size,"target_cities":len(selected),"other_country_targets_held":len(ids)-len(selected),"bounds":bounds,"file_stem":sid.replace("/","-")}))
    for w in choices:choices[w].sort(key=lambda x:(-x[0],x[1]["source_id"]))
    selected=[];left=budget
    while len(selected)<maximum:
        changed=False
        for w in ("eu","na"):
            if len(selected)>=maximum:break
            while choices[w]:
                _,c=choices[w].pop(0)
                if c["source_bytes"]>left:
                    held.append({"world":w,"source_id":c["source_id"],"reason":"batch-byte-budget","pending_cities":c["target_cities"]});continue
                selected.append(c);left-=c["source_bytes"];changed=True;break
        if not changed:break
    return {"status":"offline-source-batch-only","budget_bytes":budget,"max_source_bytes":max_source_bytes,"selected_bytes":budget-left,"target_cities":sum(x["target_cities"] for x in selected),"selected":selected,"held":held}
def main():
    q=argparse.ArgumentParser(description=__doc__);q.add_argument("export",type=pathlib.Path);q.add_argument("source_plan",type=pathlib.Path);q.add_argument("sizes_tsv",type=pathlib.Path);q.add_argument("--out",required=True,type=pathlib.Path);q.add_argument("--budget-mib",type=int,default=4300);q.add_argument("--max-sources",type=int,default=12);q.add_argument("--max-source-mib",type=int,default=768);a=q.parse_args()
    rd=lambda p:json.loads(p.read_text(encoding="utf-8-sig"))
    cat,_=normalize(rd(a.export));d=select_batches(cat,rd(a.source_plan),list(csv.reader(a.sizes_tsv.open(),delimiter="\t")),a.budget_mib*MiB,a.max_sources,a.max_source_mib*MiB)
    with a.out.open("x",encoding="utf-8") as f:json.dump(d,f,indent=2)
    print(json.dumps({k:v for k,v in d.items() if k!="held"},indent=2))
if __name__=="__main__":main()
