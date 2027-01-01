import json,pathlib
r=pathlib.Path('geo00850');base=pathlib.Path('geo00849/final');f=r/'final'
load=lambda p:json.load(p.open())
a=load(f/'audit.json');b=load(base/'audit.json');v=load(r/'review-validation.json');fresh=load(r/'connector-review.json')
old=list(base.glob('*-actual-corridors.json'));packs=list(f.glob('*-actual-corridors.json'));assert len(old)==748 and all(p.read_bytes()==(f/p.name).read_bytes() for p in old)
worlds={w:{k:a['worlds'][w][k] for k in ('catalogue_cities','cities_with_any_candidate','cities_with_both_directions','directed_candidate_corridors','largest_component','activated')} for w in ('eu','na')}
for w in worlds:worlds[w]['new_city_candidates']=worlds[w]['cities_with_any_candidate']-b['worlds'][w]['cities_with_any_candidate']
rest=sum(len(c['selected_facilities']) for p in packs for c in load(p)['corridors'])
s={'status':'private-offline-candidate-only','worlds':worlds,'baseline_pack_count':len(old),'total_pack_count':len(packs),'old_packs_byte_identical':True,'new_directed_corridors':a['new_directed_corridors'],'total_directed_corridors':a['total_directed_corridors'],'newly_replayed_directions_including_duplicate':a['replayed_candidate_corridors'],'duplicate_alternatives_held':a['alternative_directions_held'],'validated_review':v,'selected_target_cities':sum(len(x['target_ids']) for x in load(r/'manifest.json')),'connector_review':fresh,'tertiary_review':load(r/'tertiary-review.json'),'selected_rest_fuel_records':rest,'offline_tests_passed':72,'remaining_city_gaps':len(load(f/'unconnected-city-gaps.json')),'windows_postgresql_acceptance':'not-run','catalogue_sha256':a['catalogue_sha256'],'baseline_package_sha256':a['baseline_package_sha256'],'profile_candidates_changed':False,'activation':0}
(r/'review-summary.json').write_text(json.dumps(s,indent=2))
eu,na=(worlds[w] for w in ('eu','na'));total=sum(w['cities_with_any_candidate'] for w in worlds.values());count=sum(w['catalogue_cities'] for w in worlds.values())
(r/'README.md').write_text(f"""# GEO-008.50 — Exact road-node and cached access recovery

Private offline candidate-only continuation. No deployment, runtime database writes, or activation.

- {s['selected_target_cities']} outstanding city records selected; {v['regions_reviewed']} cached regional extracts reviewed and {v['regions_held']} held. {v['exact_node_candidates']} exact shape-node candidates, {v['short_connector_candidates']} bounded connector candidates and {v['tertiary_corridor_candidates']} regional tertiary-road candidates, subject to complete route verification. Short access chains retain the previous caps (6km, 8 ways, 12km full ways). Regional tertiary roads may serve as intercity corridors within 150km, with unchanged source directional/access/turn restrictions and 2.5km city junction radius. Only the exact used route evidence is retained, no residential/service networks. No raw downloads or invented links.
- Europe: {eu['cities_with_any_candidate']:,}/{eu['catalogue_cities']:,} (+{eu['new_city_candidates']}); North America: {na['cities_with_any_candidate']:,}/{na['catalogue_cities']:,} (+{na['new_city_candidates']}). Total {total:,}/{count:,} ({total/count:.1%}), {s['remaining_city_gaps']:,} remaining.
- {s['new_directed_corridors']} new unique directed corridors; {s['total_directed_corridors']:,} total, {rest:,} candidate rest/fuel records. {len(old)} preceding packs byte-identical; cumulative packs included.
- 72 offline regression tests passed; all new positive packs independently replayed. Windows PostgreSQL acceptance not run. Candidate coverage does not guarantee connected whole-world network, truck access, or overnight availability.
- Positive split/overlay graphs and connector-selection evidence included; original graph archives referenced by exact Library identifier, member, and digest. OSM data © OpenStreetMap contributors, ODbL 1.0.
""")
print(json.dumps(s,indent=2))
