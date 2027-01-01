"""Recheck pilot source tags and stored path evidence; no runtime changes."""
import argparse,json,pathlib
from decimal import Decimal
from prepare_osm import directions,demand
from actual_catalogue import verify_pack

def verify(source,dirs):
    import osmium
    graphs=[json.loads((d/"graph.json").read_text()) for d in dirs]
    required={int(w) for g in graphs for w in g["pilot_admitted_ways"]}
    seen={}
    class Reader(osmium.SimpleHandler):
        def way(self,w):
            if w.id in required:seen[w.id]=dict(w.tags)
    Reader().apply_file(str(source))
    demand(set(seen)==required,"Missing raw source tags")
    reports=[]
    for d,g in zip(dirs,graphs):
        profile=Decimal(g["pilot_profile"]["maximum_loaded_axle_t"])
        proof=g["pilot_admitted_ways"]; idx={e["id"]:e for e in g["edges"]}
        for wid,p in proof.items():
            raw=seen[int(wid)]
            demand(raw.get("maxaxleload")==p["maxaxleload"] and profile<=Decimal(p["maxaxleload"]),"Raw limit/profile mismatch")
            demand(directions(raw)==((),"conditional-or-vehicle-limit") and not any(k.endswith(":conditional") for k in raw),"Unexpected restriction relaxation")
            demand(list(directions({k:v for k,v in raw.items() if k!="maxaxleload"})[0])==p["directions"],"Raw direction mismatch")
        for e in idx.values():
            if str(e["way"]) in proof:demand(int(e["id"].rsplit(":",1)[1]) in proof[str(e["way"])]["directions"],"Graph direction mismatch")
        count=0
        for name in ("profile-candidates.json","standalone-profile-candidates.json"):
            pack=json.loads((d/name).read_text())
            demand(pack["status"]=="profile-candidate-only" and pack["general_network_eligible"] is False and pack["pilot_profile"]==g["pilot_profile"],"Pilot isolation mismatch")
            count+=verify_pack(g,pack)
            for c in pack["corridors"]:
                limits={str(idx[e]["way"]):proof[str(idx[e]["way"])]["maxaxleload"] for e in c["source_edge_ids"] if str(idx[e]["way"]) in proof}
                demand(c["status"]=="profile-candidate-only" and limits==c["pilot_axle_limits_t"] and c["pilot_min_limit_t"]==(str(min(map(Decimal,limits.values()))) if limits else None),"Path evidence mismatch")
        reports.append({"profile":str(profile),"region":g["region"],"raw_ways_checked":len(proof),"replayed_corridors":count})
    return reports

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("source",type=pathlib.Path);p.add_argument("directories",nargs="+",type=pathlib.Path);a=p.parse_args()
    print(json.dumps(verify(a.source,a.directories),indent=2))
