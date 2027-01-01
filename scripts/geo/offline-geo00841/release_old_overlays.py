"""Release redundant local access overlays only after matching saved checkpoint bytes."""
import hashlib,json,pathlib,zipfile
r=pathlib.Path('geo00841');sha=lambda p:hashlib.file_digest(p.open('rb'),'sha256').hexdigest();references=json.load(open(r/'baseline-reference.json'))['required_prior_graph_packages'];active={p.resolve() for p in (r/'prior-graphs').glob('*.json')};results=[]
for d in ('geo00839','geo00840'):
 ref=next(x for x in references if 'GEO-008.'+d[-2:]+'-' in x['filename']);archive=pathlib.Path('/mnt/data')/ref['filename'];assert sha(archive)==ref['sha256']
 with zipfile.ZipFile(archive) as z:
  for p in sorted(pathlib.Path(d,'graphs').glob('*access*-candidates.json')):
   assert p.resolve() not in active and not p.is_symlink();member='prepared-graphs/'+p.name;assert member in z.namelist();digest=sha(p);assert hashlib.sha256(z.read(member)).hexdigest()==digest
   results.append({'released_path':str(p),'bytes':p.stat().st_size,'sha256':digest,'saved_package':ref['filename'],'library_file_id':ref['library_file_id'],'archive_sha256':ref['sha256'],'archive_member':member})
   p.unlink()
(r/'prior-overlay-release.json').write_text(json.dumps(results,indent=2));print('Released verified redundant overlays',len(results),'bytes',sum(x['bytes'] for x in results))
