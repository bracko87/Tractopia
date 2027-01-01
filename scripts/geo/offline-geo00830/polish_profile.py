"""Private 8 t profile-only extension on newly available neighbouring Polish extracts."""
import json,pathlib,sys
from actual_catalogue import normalize,verify_pack
from vehicle_access_pilot import build,baseline_seeds,mark_profile_pack
from connect_catalogue import connect
from profile_seams import merge,anchors,routes,baseline_anchors
from prepare_osm import demand
r=pathlib.Path('geo00830');old=pathlib.Path('geo00828/pilot');base=pathlib.Path('geo00827');name=sys.argv[1]
cat,_=normalize(json.load(open('restore/Tractopia-city-full.json')));eu=next(w for w in cat['worlds'] if w['world']=='eu');real={c['id']:c for c in eu['cities']}
seeds=baseline_seeds(base)
scope=next(s for s in json.load(open(base/'source-plan.json'))['sources'] if s['world']=='eu' and s['source_id']==name)
targets=sorted(cid for cid in set(scope['city_ids'])-set(seeds) if real[cid]['country']=='PL')
out=r/'profile'/name;out.mkdir(parents=True,exist_ok=False)
def write(n,x):(out/n).write_text(json.dumps(x,separators=(',',':'),ensure_ascii=False))
g,p=build(r/'sources'/(name+'.osm.pbf'),json.load(open(r/'sources'/(name+'-receipt.json'))),name,'8',cat,seeds,targets)
write('graph.json',g);write('existing-anchor-candidates.json',p)
s=connect({**g,'status':'candidate-only'},cat);verify_pack(g,s)
mark_profile_pack(g,s,'8',{int(k):v for k,v in g['pilot_admitted_ways'].items()});s['pilot_scope']='standalone-regional-not-network-attached'
write('standalone-profile-candidates.json',s)
left=anchors(s,real,g);entry={'region':name,'profile_t':'8','target_count':len(targets),'standalone_target_ids':sorted(set(left)&set(targets)),'direct_anchor_directions':len(p['corridors']),'standalone_directions':len(s['corridors']),'seams':[]}
for other in ('lodzkie','wielkopolskie'):
 h=json.load(open(old/(other+'-8')/'graph.json'));pp=json.load(open(old/(other+'-8')/'standalone-profile-candidates.json'));right=anchors(pp,real,h)
 try:
  gg,info=merge(g,h)
  if gg is not None:
   a={k:v for k,v in left.items() if k not in right};b={k:v for k,v in right.items() if k not in left}
   ps,stats=routes(gg,a,b,'regional-seam',eu['kind']);info.update(stats)
   if ps['corridors']:write(other+'-seam-graph.json',gg);write(other+'-seam-pack.json',ps)
   ga,astats=routes(gg,{**a,**b},baseline_anchors(seeds,real,gg),'existing-anchor',eu['kind']);info['existing_anchor']=astats
   if ga['corridors']:write(other+'-attachment-graph.json',gg);write(other+'-attachment-pack.json',ga)
 except ValueError as exc:info={'reason':str(exc),'directions':0}
 info['other_region']=other;entry['seams'].append(info)
write('summary.json',entry);print(json.dumps(entry),flush=True)
