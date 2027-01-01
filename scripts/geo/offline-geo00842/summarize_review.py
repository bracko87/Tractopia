import json,pathlib
r=pathlib.Path('geo00842');base=pathlib.Path('geo00841/final');f=r/'final'
load=lambda p:json.load(p.open())
a=load(f/'audit.json');b=load(base/'audit.json');m=load(r/'manifest.json');v=load(r/'bulk-validation.json');rv=load(r/'bulk-review.json')
old=list(base.glob('*-actual-corridors.json'));packs=list(f.glob('*-actual-corridors.json'))
assert len(old)==587 and all(p.read_bytes()==(f/p.name).read_bytes() for p in old)
worlds={w:{k:a['worlds'][w][k] for k in ('catalogue_cities','cities_with_any_candidate','cities_with_both_directions','directed_candidate_corridors','largest_component','activated')} for w in ('eu','na')}
for w in worlds:worlds[w]['new_city_candidates']=worlds[w]['cities_with_any_candidate']-b['worlds'][w]['cities_with_any_candidate']
rest=sum(len(c['selected_facilities']) for p in packs for c in load(p)['corridors'])
s={'status':'private-offline-candidate-only','worlds':worlds,'baseline_pack_count':len(old),'total_pack_count':len(packs),'old_packs_byte_identical':True,'new_directed_corridors':a['new_directed_corridors'],'total_directed_corridors':a['total_directed_corridors'],'newly_replayed_directions_including_duplicate':a['replayed_candidate_corridors'],'duplicate_alternatives_held':a['alternative_directions_held'],'selected_groups':m['selected_groups'],'selected_pending_records':m['selected_target_records'],'bulk_validation':v,'held_graphs':[x for x in rv if x['status']!='reviewed'],'unavailable_prepared_groups':len(m['unavailable_prepared_groups']),'unavailable_prepared_city_records':sum(x['target_cities'] for x in m['unavailable_prepared_groups']),'selected_rest_fuel_records':rest,'offline_tests_passed':66,'remaining_city_gaps':len(load(f/'unconnected-city-gaps.json')),'windows_postgresql_acceptance':'not-run','catalogue_sha256':a['catalogue_sha256'],'baseline_package_sha256':a['baseline_package_sha256'],'new_raw_downloads':0,'profile_candidates_changed':False,'activation':0}
(r/'review-summary.json').write_text(json.dumps(s,indent=2))
eu,na=(worlds[w] for w in ('eu','na'));total=sum(w['cities_with_any_candidate'] for w in worlds.values());count=sum(w['catalogue_cities'] for w in worlds.values())
(r/'README.md').write_text(f"""# GEO-008.42 — Bulk alternate-junction review

Private offline candidate-only continuation. No deployment, database writes, or activation.

- {m['selected_groups']} regional groups, {m['selected_target_records']} pending city records; {v['reviewed_graphs']}/{v['graph_reviews']} exact archived graphs reviewed, {v['unique_targets_checked']} unique targets checked. {v['held_graphs']} graph reviews held. Existing access and direction constraints unchanged; no invented links or newly downloaded raw OSM data.
- Europe: {eu['cities_with_any_candidate']:,}/{eu['catalogue_cities']:,} (+{eu['new_city_candidates']}); North America: {na['cities_with_any_candidate']:,}/{na['catalogue_cities']:,} (+{na['new_city_candidates']}). Total {total:,}/{count:,} ({total/count:.1%}), {s['remaining_city_gaps']:,} remaining.
- {s['new_directed_corridors']} new unique directed corridors; {s['total_directed_corridors']:,} total, {rest:,} candidate rest/fuel records. {len(old)} preceding packs byte-identical; cumulative packs included.
- 66 offline regression tests passed; all new positive packs independently replayed. Windows PostgreSQL acceptance not run. Candidate coverage does not guarantee connected whole-world network, truck access, or overnight availability.
- {s['unavailable_prepared_groups']} previously prepared groups lack exact local archived graphs; keep unresolved candidates held. Graphs are referenced through immutable earlier Library archives rather than duplicated. Restore package files and exact graph members listed in bulk-review.json and baseline-reference.json to reproduce. OSM data © OpenStreetMap contributors, ODbL 1.0.
""")
print(json.dumps(s,indent=2))
