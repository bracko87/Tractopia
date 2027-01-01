"""Release verified Austria raw cache only after cumulative package is saved in Library."""
import hashlib,json,os,pathlib,sys,zipfile
r=pathlib.Path('geo00841');p=pathlib.Path(sys.argv[1]);expected=sys.argv[2];library_id=sys.argv[3];sha=lambda p:hashlib.file_digest(p.open('rb'),'sha256').hexdigest();assert sha(p)==expected and os.getxattr(p,'user.library-file-id').decode()==library_id
q=json.load(open(r/'logs/austria-result.json'));assert q['status']=='prepared';raw=r/'sources/austria.osm.pbf';rec=json.load(open(r/'sources/austria-receipt.json'));assert raw.stat().st_size==rec['received_bytes'] and sha(raw)==rec['sha256'];graph=r/'graphs/austria-candidates.json';assert sha(graph)==q['checkpoint_files'][graph.name]
with zipfile.ZipFile(p) as z:
 assert z.testzip() is None
 assert hashlib.sha256(z.read('prepared-graphs/austria-candidates.json')).hexdigest()==sha(graph)
 assert hashlib.sha256(z.read('source-receipts/austria-receipt.json')).hexdigest()==sha(r/'sources/austria-receipt.json')
 audit=json.loads(z.read('workflow/target-review.json'));assert any(x['region']=='austria' and x['status']=='prepared' and x['verification']=='pass' for x in audit)
 summary=json.loads(z.read('workflow/review-summary.json'));assert summary['old_packs_byte_identical'] and summary['offline_tests_passed']==65
result={'released_source':'austria','raw_bytes':raw.stat().st_size,'raw_sha256':rec['sha256'],'saved_package':p.name,'package_sha256':expected,'library_file_id':library_id,'retained_source':'sweden','reason':'Austria graph and source receipt byte-verified in saved cumulative package; Sweden raw retained for remaining restricted-road review'}
raw.unlink();(r/'post-save-cache-release.json').write_text(json.dumps(result,indent=2));print(json.dumps(result))
