"""Recheck exact regional endpoints, directional path evidence and topology."""
import argparse,pathlib,json
from connect_catalogue import connectivity
from actual_catalogue import verify_pack
from vehicle_access_pilot import mark_profile_pack
from profile_seams import load

def run(root,pilot):
    audit=load(root/'audit.json')
    for x in audit['profiles']:
        p=x['profile_t'];g=load(root/(p+'-regional-seam-graph.json'));s=load(root/(p+'-regional-seam-pack.json'));attach=load(root/(p+'-existing-anchor-pack.json'))
        base=[load(pilot/'pilot'/f'{region}-{p}'/'standalone-profile-candidates.json') for region in ('lodzkie','wielkopolskie')]
        assert verify_pack(g,s)==len(s['corridors'])
        assert verify_pack(g,attach)==len(attach['corridors'])
        orig=load(root/(p+'-regional-seam-pack.json'));mark_profile_pack(g,s,p,{int(k):v for k,v in g['pilot_admitted_ways'].items()});assert s==orig
        before=sum([b['corridors'] for b in base],[]);allc=before+s['corridors']
        endpoint_sets=[{(c[f+'_city_id'],c[f+'_road_node']) for c in b['corridors'] for f in ('from','to')} for b in base]
        cities={c['city_id']:c for b,ep in zip(base,endpoint_sets) for c in b['cities'] if (c['city_id'],c['candidate_road_node']) in ep}
        x['before_city_topology']={k:v for k,v in connectivity(list(cities.values()),before).items() if k!='coverage_gaps'}
        x['after_city_topology']={k:v for k,v in connectivity(list(cities.values()),allc).items() if k!='coverage_gaps'}
        idx={e['id']:e for e in g['edges']}
        for c in s['corridors']:
            a=(c['from_city_id'],c['from_road_node']);b=(c['to_city_id'],c['to_road_node'])
            assert (a in endpoint_sets[0] and b in endpoint_sets[1]) or (b in endpoint_sets[0] and a in endpoint_sets[1]),"Not exact standalone endpoints"
            assert {idx[e]['exclusive_source'] for e in c['source_edge_ids'] if idx[e]['exclusive_source']}=={'a','b'}
        parents={int(n):int(n) for n in g['junctions']}
        def rootnode(n):
            while parents[n]!=n:parents[n]=parents[parents[n]];n=parents[n]
            return n
        for e in g['edges']:parents[rootnode(e['from'])]=rootnode(e['to'])
        x['cross_anchor_pairs_in_same_weak_road_component']=sum(rootnode(a)==rootnode(b) for _,a in endpoint_sets[0] for _,b in endpoint_sets[1])
        x['routes']=[{'from':c['from'],'to':c['to'],'distance_m':c['road_anchor_distance_m'],'minimum_axle_limit_t':c['pilot_min_limit_t']} for c in s['corridors']]
        print(p,x['before_city_topology'],x['after_city_topology'],x['cross_anchor_pairs_in_same_weak_road_component'])
    audit.update(status='private-profile-candidate-only',general_network_unchanged=True,previous_general_cities=5251,previous_general_total=9404,previous_general_directions=8984,offline_tests_passed=56,windows_database_test='not-run',activated=0)
    (root/'audit.json').write_text(json.dumps(audit,indent=2,ensure_ascii=False))
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('root',type=pathlib.Path);p.add_argument('pilot',type=pathlib.Path);a=p.parse_args();run(a.root,a.pilot)
