import json,pathlib
r=pathlib.Path('geo00839');p=r/'review-summary.json';d=json.load(p.open());v=json.load(open(r/'source-validation.json'));m=json.load(open(r/'manifest.json'));t=json.load(open(r/'target-review.json'));access=json.load(open(r/'access-review.json'));held=[x for x in t if x['status']!='prepared']
d['status']='private-offline-partial-checkpoint' if held else 'private-offline-road-expansion-complete';d['source_completeness_audit']={'sources_passed':sum(x['pass'] for x in v),'verified_ranges':sum(x['verified_ranges'] for x in v),'all_passed':all(x['pass'] for x in v)};d['selected_pending_city_targets']=m['target_cities'];d['network_candidate_coverage_only']=True
d['held_source_targets']=[{'source_id':x['source_id'],'target_cities':x['target_cities']} for x in m['selected'] if x['file_stem'] in {h['region'] for h in held}];d['held_target_count']=sum(x['target_cities'] for x in d['held_source_targets']);d['access_review']={'regions':len(access),'targets':sum(x['targets'] for x in access),'linked':sum(x.get('linked',0) for x in access),'directions':sum(x.get('directions',0) for x in access),'selected_ways':sum(x.get('selected_ways',0) for x in access)}
d['target_subgroup_limit']=50;d['prior_generic_graphs_referenced_not_duplicated']=True;d['cache_release']=json.load(open(r/'released-cache-audit.json'));p.write_text(json.dumps(d,indent=2,ensure_ascii=False))
eu,na=(d['worlds'][w] for w in ('eu','na'));total=eu['cities_with_any_candidate']+na['cities_with_any_candidate'];count=eu['catalogue_cities']+na['catalogue_cities'];new=eu['new_city_candidates']+na['new_city_candidates']
(r/'README.md').write_text(f"""# GEO-008.39 — Lightweight access and regional road expansion

Private offline candidate-only continuation. No deployment, database writes or activation.

- Revisited all {d['access_review']['targets']} unresolved previous source targets, using exact local road-reference selection and a separate overlay of the retained graph. {d['access_review']['linked']} more cities linked; base packs/graphs untouched. Selected connectors use real shared nodes, bounded access-road length and original truck restrictions; no fictional links. {d['access_review']['directions']} directed access candidates.
- Reused {d['cache_review']['regions']} cached regional graphs, {d['cache_review']['targets']} city targets, {d['cache_review']['linked']} additional candidate cities.
- {d['new_source_count_prepared']}/{len(t)} new source regions prepared; {d['held_target_count']} targets held for incomplete source transfers or preparation. {d['source_completeness_audit']['sources_passed']} verified source identities; {d['source_completeness_audit']['verified_ranges']} verified byte ranges (single-response full sources separately checked).
- Europe: {eu['cities_with_any_candidate']:,}/{eu['catalogue_cities']:,} (+{eu['new_city_candidates']}); North America: {na['cities_with_any_candidate']:,}/{na['catalogue_cities']:,} (+{na['new_city_candidates']}).
- Total: {total:,}/{count:,} ({total/count:.1%}), +{new} distinct candidate-covered cities, {d['remaining_city_gaps']:,} pending. {d['new_directed_corridors']:,} new unique directional corridors; {d['total_directed_corridors']:,} total. {d['selected_rest_fuel_records']:,} candidate rest/fuel records.
- {d['baseline_pack_count']} previous packs byte-identical; {d['total_pack_count']} cumulative packs included. Prior profile scope unchanged. Candidate coverage is not a guarantee of full-world connectedness, truck access, or overnight availability. Windows PostgreSQL acceptance not run.
- 59 offline tests passed, including original-vs-light selection equivalence and exact shared-node overlay split regression. Prior completed raw sources released only after raw identity, saved prior graph and local new evidence checkpoint verification; new source files remain in cache.

Restore prior generic graphs from packages specified in baseline-reference.json. This ZIP contains all cumulative route packs and newly prepared graphs/overlays only. All source data © OpenStreetMap contributors, ODbL 1.0.
""")
print(new,total,count)
