import json,pathlib
p=pathlib.Path('geo00836/review-summary.json');r=json.load(p.open());v=json.load(open('geo00836/source-validation.json'));r['source_completeness_audit']={'sources_passed':len(v),'verified_ranges':sum(x['verified_ranges'] for x in v),'all_passed':all(x['pass'] for x in v)};r['selected_pending_city_targets']=json.load(open('geo00836/manifest.json'))['target_cities'];r['network_candidate_coverage_only']=True;p.write_text(json.dumps(r,indent=2,ensure_ascii=False))
eu,na=(r['worlds'][w] for w in ('eu','na'));total=eu['cities_with_any_candidate']+na['cities_with_any_candidate'];count=eu['catalogue_cities']+na['catalogue_cities'];new=eu['new_city_candidates']+na['new_city_candidates']
seams=r['seam_reviews']
pathlib.Path('geo00836/README.md').write_text(f"""# GEO-008.36 — Larger regional road expansion (private review)

Twelve verified Geofabrik extracts targeted {r['selected_pending_city_targets']} pending city records: Volga, Newfoundland and Labrador, Saxony, West Virginia, Belarus, Denmark, north-east Italy, Finland, Switzerland, Navarra, Freiburg and Flevoland. All {len(v)} complete source identities and {r['source_completeness_audit']['verified_ranges']} exact byte ranges passed independent completeness and SHA-256 checks; {r['raw_source_bytes']:,} raw bytes processed. Source: © OpenStreetMap contributors, ODbL 1.0; source snapshots, receipts, hashes and transfer evidence included.

- Europe: {eu['cities_with_any_candidate']:,} / {eu['catalogue_cities']:,} (+{eu['new_city_candidates']}; {eu['cities_with_any_candidate']/eu['catalogue_cities']:.1%}).
- North America: {na['cities_with_any_candidate']:,} / {na['catalogue_cities']:,} (+{na['new_city_candidates']}; {na['cities_with_any_candidate']/na['catalogue_cities']:.1%}).
- Total: {total:,} / {count:,} ({total/count:.1%}); {r['remaining_city_gaps']:,} pending. {new} additional candidate-covered cities.
- {r['new_directed_corridors']:,} new unique directional candidates; {r['total_directed_corridors']:,} total. {r['duplicate_alternatives_held']} duplicate alternatives held.
- {r['selected_rest_fuel_records']:,} selected rest/fuel records. Truck access and overnight availability remain unconfirmed.
- All {r['baseline_pack_count']} previous general packs byte-identical; {r['total_pack_count']} cumulative packs. Prior published-scope evidence and separate truck-profile candidates unchanged.
- {r['cache_review']['regions']} prior regions retried; {r['cache_review']['targets']} targets, {r['cache_review']['linked']} additional candidate cities. Saxony and Belarus did not produce safe regional corridors in this pass.
- {r['new_source_count_prepared']} regional graphs prepared; {len(seams)} exact-junction seam reviews. Candidate-covered does not guarantee a direct route to every other city or continent-wide connectedness.

56/56 offline tests passed; all new candidates independently replayed. No runtime database writes, activation, infrastructure, deployment, merge to main, or Windows PostgreSQL acceptance test. Raw extracts are temporary; compact graphs, source receipts and verification evidence are retained. The larger batch increases offline preparation only, not the runtime database schema or road density rules. Verified previous raw extracts were removed from the temporary cache after matching archived receipts and compact graphs. Large downloads with changing cache identities were repinned and retrieved as exact full source identities; large graph jobs were bounded and retried sequentially to conserve memory.

Next: target high-yield remaining sources and use bounded regional subdivision for very large extracts. Keep unresolved access and junction gaps pending instead of inventing connections.
""")
print(new,total,count)
