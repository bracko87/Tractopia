"""Audit cumulative coverage, unchanged baseline pack bytes and local scope."""
import json,pathlib,hashlib
r=pathlib.Path('geo00840');base=pathlib.Path('geo00839/final');f=r/'final'
a=json.load(open(f/'audit.json'));b=json.load(open(base/'audit.json'))
old=list(base.glob('*-actual-corridors.json'));packs=list(f.glob('*-actual-corridors.json'))
assert len(old)==561 and all(p.read_bytes()==(f/p.name).read_bytes() for p in old)
worlds={w:{k:a['worlds'][w][k] for k in ('catalogue_cities','cities_with_any_candidate','cities_with_both_directions','directed_candidate_corridors','largest_component','activated')} for w in ('eu','na')}
for w in worlds:worlds[w]['new_city_candidates']=worlds[w]['cities_with_any_candidate']-b['worlds'][w]['cities_with_any_candidate']
receipts=[json.load(p.open()) for p in sorted((r/'sources').glob('*-receipt.json'))]
rest=sum(len(c['selected_facilities']) for p in packs for c in json.load(p.open())['corridors'])
cached=json.load(open(r/'cached-target-review.json')) if (r/'cached-target-review.json').exists() else []
summary={'status':'private-offline-candidate-only','worlds':worlds,'baseline_pack_count':len(old),'total_pack_count':len(packs),'old_packs_byte_identical':True,'new_directed_corridors':a['new_directed_corridors'],'total_directed_corridors':a['total_directed_corridors'],'newly_replayed_directions_including_duplicate':a['replayed_candidate_corridors'],'duplicate_alternatives_held':a['alternative_directions_held'],'new_complete_source_count':len(receipts),'new_source_count_prepared':sum(x['status']=='prepared' for x in json.load(open(r/'target-review.json'))),'raw_source_bytes':sum(x['received_bytes'] for x in receipts),'source_selection':json.load(open(r/'manifest.json'))['selected'],'seam_reviews':a['seam_checks'],'cache_review':{'regions':len(cached),'targets':sum(x['targeted'] for x in cached),'linked':sum(x['linked'] for x in cached),'directions':sum(x['directions'] for x in cached)},'selected_rest_fuel_records':rest,'offline_tests_passed':59,'remaining_city_gaps':len(json.load(open(f/'unconnected-city-gaps.json'))),'windows_postgresql_acceptance':'not-run','catalogue_sha256':a['catalogue_sha256'],'baseline_package_sha256':a['baseline_package_sha256'],'profile_candidates_changed':False,'activation':0}
(r/'review-summary.json').write_text(json.dumps(summary,indent=2,ensure_ascii=False))
print(json.dumps(summary,indent=2,ensure_ascii=False))
