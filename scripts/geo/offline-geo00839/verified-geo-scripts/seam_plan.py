"""Bound seam work to promising shared OSM junctions in the same game world."""
import argparse, json, pathlib
from prepare_osm import demand

def junction_index(path):
    """Read just the top-level status, world and junctions prefix of a source graph.

    This is only seam *selection*: retained paths still use the full graph and
    exact coordinate, access and source-exclusive path replay. Decode JSON keys
    and values, rather than scanning text for a potentially nested key.
    """
    decoder=json.JSONDecoder();needed={"status","world","junctions"};found={}
    with path.open(encoding="utf-8-sig") as f:
        buf=f.read(4*1024*1024);pos=0
        def more():
            nonlocal buf
            part=f.read(4*1024*1024)
            if not part:return False
            buf+=part;return True
        def whitespace():
            nonlocal pos
            while True:
                while pos<len(buf) and buf[pos] in " \r\n\t":pos+=1
                if pos<len(buf) or not more():return
        def character(expected):
            nonlocal pos
            whitespace();demand(pos<len(buf) and buf[pos]==expected,"Malformed source graph prefix");pos+=1
        def value():
            nonlocal pos
            whitespace()
            while True:
                try:
                    v,end=decoder.raw_decode(buf,pos)
                    # A numeric value at the exact chunk boundary could be incomplete.
                    if end==len(buf) and more():continue
                    pos=end;return v
                except json.JSONDecodeError:
                    if not more():raise
        character("{")
        while needed-found.keys():
            key=value();demand(isinstance(key,str),"Invalid source graph key");character(":");v=value()
            if key in needed:
                demand(key not in found,"Duplicate source graph index key");found[key]=v
            if needed<=found.keys():break
            whitespace();character(",")
        demand(found["status"]=="candidate-only","Invalid source graph status")
        demand(isinstance(found["junctions"],dict),"Invalid source junctions")
        return found["world"],{int(n) for n in found["junctions"]}

def read_index(directory):
    return {f.stem.removesuffix("-candidates"):junction_index(f) for f in sorted(directory.glob("*-candidates.json"))}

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
    pairs=choose_seams(read_index(a.new),read_index(a.prior),limit=1)
    with a.out.open("x") as f:json.dump([p["pair"] for p in pairs],f)
    with a.audit.open("x") as f:json.dump(pairs,f,indent=2)
    print("Selected",len(pairs),"same-world seam checks")
if __name__=="__main__":main()
