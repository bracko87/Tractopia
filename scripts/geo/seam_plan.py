"""Bound seam work to promising shared OSM junctions in the same game world."""
import argparse, json, pathlib
from prepare_osm import demand

def read_index(directory):
    out={}
    for f in sorted(directory.glob("*-candidates.json")):
        d=json.loads(f.read_text());name=f.stem.removesuffix("-candidates")
        demand(d["status"]=="candidate-only","Invalid source graph status")
        out[name]=(d["world"],{int(n) for n in d["junctions"]})
    return out

def choose_seams(new,prior,limit=2):
    demand(1<=limit<=4,"Invalid seam budget")
    all_sources={**prior,**new};chosen={}
    for name,(world,nodes) in new.items():
        possibilities=[]
        for other,(otherworld,othernodes) in all_sources.items():
            if name==other or world!=otherworld or nodes.isdisjoint(othernodes):continue
            possibilities.append((len(nodes&othernodes),other))
        for count,other in sorted(possibilities,key=lambda x:(-x[0],x[1]))[:limit]:
            chosen[tuple(sorted((name,other)))]=count
    return [{"pair":list(k),"shared_junction_ids":v,"status":"seam-review-only"} for k,v in sorted(chosen.items(),key=lambda x:(-x[1],x[0]))]

def main():
    q=argparse.ArgumentParser(description=__doc__);q.add_argument("--new",required=True,type=pathlib.Path);q.add_argument("--prior",required=True,type=pathlib.Path);q.add_argument("--out",required=True,type=pathlib.Path);q.add_argument("--audit",required=True,type=pathlib.Path);a=q.parse_args()
    pairs=choose_seams(read_index(a.new),read_index(a.prior))
    with a.out.open("x") as f:json.dump([p["pair"] for p in pairs],f)
    with a.audit.open("x") as f:json.dump(pairs,f,indent=2)
    print("Selected",len(pairs),"same-world seam checks")
if __name__=="__main__":main()
