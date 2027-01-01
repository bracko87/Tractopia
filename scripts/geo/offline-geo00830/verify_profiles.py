"""Recheck newly admitted raw axle tags and all new private path evidence."""
import json,pathlib,subprocess,sys
from actual_catalogue import verify_pack
from vehicle_access_pilot import mark_profile_pack
from verify_vehicle_pilot import verify
r=pathlib.Path('geo00830');reports=[]
for d in sorted((r/'profile').glob('*')):
 if not (d/'summary.json').exists():continue
 path=d/'profile-candidates.json'
 if not path.exists():path.symlink_to('existing-anchor-candidates.json')
 raw=r/'sources'/(d.name+'.osm.pbf')
 reports.extend(verify(raw,[d]))
 path.unlink()
 for f in d.glob('*-seam-pack.json'):
  g=json.load(open(str(f).replace('-pack.json','-graph.json')));p=json.load(f.open());n=verify_pack(g,p)
  mark_profile_pack(g,p,'8',{int(k):v for k,v in g['pilot_admitted_ways'].items()})
  assert p==json.load(f.open())
  assert p['general_network_eligible'] is False
  idx={e['id']:e for e in g['edges']}
  for c in p['corridors']:assert {idx[e]['exclusive_source'] for e in c['source_edge_ids'] if idx[e]['exclusive_source']}=={'a','b'}
  reports.append({'region':d.name,'seam':f.name,'replayed_corridors':n})
 for f in d.glob('*-attachment-pack.json'):
  g=json.load(open(str(f).replace('-pack.json','-graph.json')));p=json.load(f.open());n=verify_pack(g,p)
  mark_profile_pack(g,p,'8',{int(k):v for k,v in g['pilot_admitted_ways'].items()});assert p==json.load(f.open())
  reports.append({'region':d.name,'attachment':f.name,'replayed_corridors':n})
(r/'profile-verification.json').write_text(json.dumps(reports,indent=2));print(json.dumps(reports),flush=True)
