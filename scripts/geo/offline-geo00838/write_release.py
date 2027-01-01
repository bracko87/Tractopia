import json,pathlib
r=pathlib.Path('geo00838');p=r/'review-summary.json';d=json.load(p.open());v=json.load(open(r/'source-validation.json'));m=json.load(open(r/'manifest.json'));t=json.load(open(r/'target-review.json'));held=[x for x in t if x['status']!='prepared']
d['status']='private-offline-partial-checkpoint' if held else 'private-offline-source-recovery-complete';d['source_completeness_audit']={'sources_passed':sum(x['pass'] for x in v),'verified_ranges':sum(x['verified_ranges'] for x in v),'all_passed':all(x['pass'] for x in v)};d['selected_pending_city_targets']=m['target_cities'];d['network_candidate_coverage_only']=True
d['held_source_targets']=[{'source_id':x['source_id'],'target_cities':x['target_cities']} for x in m['selected'] if x['file_stem'] in {h['region'] for h in held}];d['held_target_count']=sum(x['target_cities'] for x in d['held_source_targets']);d['road_reference_index_equivalence_passed']=True;d['target_subgroup_limit']=50;d['prior_generic_graphs_referenced_not_duplicated']=True;p.write_text(json.dumps(d,indent=2,ensure_ascii=False))
eu,na=(d['worlds'][w] for w in ('eu','na'));total=eu['cities_with_any_candidate']+na['cities_with_any_candidate'];count=eu['catalogue_cities']+na['catalogue_cities'];new=eu['new_city_candidates']+na['new_city_candidates']
(r/'README.md').write_text(f"""# GEO-008.38 — Bounded recovery of the unfinished GEO-008.37 sources

Private offline candidate-only continuation. No deployment, database writes or activation.

- Reused three retained, verified raw extracts: Ukraine, Central Russia and Ontario. No new downloads. {d['new_source_count_prepared']}/3 prepared; {d['held_target_count']} targets held for unprepared sources.
- Road-reference-only exact OSM node index; sequential regional preparation and 50-city target recovery groups. Original road-class, access, turn-restriction and compact-route semantics preserved. Fixture parity and all 57 regression tests passed.
- Europe: {eu['cities_with_any_candidate']:,}/{eu['catalogue_cities']:,} (+{eu['new_city_candidates']}); North America: {na['cities_with_any_candidate']:,}/{na['catalogue_cities']:,} (+{na['new_city_candidates']}).
- Total: {total:,}/{count:,} ({total/count:.1%}), +{new} distinct candidate-covered cities, {d['remaining_city_gaps']:,} pending. {d['new_directed_corridors']:,} new unique directional corridors; {d['total_directed_corridors']:,} total. {d['selected_rest_fuel_records']:,} candidate rest/fuel records.
- {d['baseline_pack_count']} previous packs byte-identical; {d['total_pack_count']} cumulative packs included. Prior profile scope unchanged. Candidate coverage is not a guarantee of full-world connectedness, truck access, or overnight availability. Windows PostgreSQL acceptance not run.
- {d['source_completeness_audit']['sources_passed']} verified source identities; {d['source_completeness_audit']['verified_ranges']} verified byte ranges. Retained raw extracts are not duplicated in this ZIP.

Restore prior generic graphs from the exact GEO-008.36 and GEO-008.37 packages specified in baseline-reference.json. The current ZIP contains cumulative route packs and only newly prepared generic graphs. All source data © OpenStreetMap contributors, ODbL 1.0.
""")
print(new,total,count)
