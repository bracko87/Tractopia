import sys,pathlib,json,subprocess,re,hashlib
import osmium
r=pathlib.Path('geo00830');g=next(x for x in json.load(open(r/'manifest.json'))['selected'] if x['file_stem']==sys.argv[1]);name=g['file_stem'];raw=r/'sources'/(name+'.osm.pbf');tmp=r/'sources'/(name+'.part');headers=r/'sources'/(name+'-headers.txt');rec=r/'sources'/(name+'-receipt.json');graph=r/'graphs'/(name+'-candidates.json');cap=g['source_bytes']+2*1024**2
run=subprocess.run(['curl','-fLsS','--max-time','360','--max-filesize',str(cap),'-D',str(headers),g['url'],'-o',str(tmp)])
h={};status=''
if headers.exists():
 for line in headers.read_text().splitlines():
  if line.startswith('HTTP/'):status=line;h={}
  elif ':' in line:
   k,v=line.split(':',1);h[k.lower()]=v.strip()
size=tmp.stat().st_size if tmp.exists() else 0;length=h.get('content-length','')
if run.returncode or not re.match(r'HTTP/\S+ 200(?: |$)',status) or not length.isdigit() or size!=int(length) or not 0<size<=cap:raise SystemExit(f'HELD: source download incomplete {size} {length} {run.returncode}')
reader=osmium.io.Reader(osmium.io.File(str(tmp),'pbf'))
try:header=reader.header();stamp=header.get('osmosis_replication_timestamp');base=header.get('osmosis_replication_base_url')
finally:reader.close()
if not stamp or not base or not base.startswith('https://download.geofabrik.de/'):raise SystemExit('HELD: missing source replication identity')
tmp.rename(raw)
rec.write_text(json.dumps({'source_url':g['url'],'received_bytes':size,'planned_bytes':g['source_bytes'],'get_content_length':int(length),'etag':h.get('etag'),'last_modified':h.get('last-modified'),'snapshot':stamp,'replication_base_url':base,'sha256':hashlib.file_digest(raw.open('rb'),'sha256').hexdigest(),'status':'complete-source'},indent=2))
print('Source ready',name,size,stamp,flush=True)
cmd=[sys.executable,str(r/'scripts/prepare_osm.py'),'--source',str(raw),'--source-url',g['url'],'--world',g['world'],'--country',g['country'],'--region',g['region'],'--catalogue',str(r/(g['world']+'-catalogue.json')),'--major-secondary','--source-plan-batch','--bounds',*map(str,g['bounds']),'--out',str(graph)]
with (r/'logs'/(name+'-prepare.log')).open('w') as f:run=subprocess.run(cmd,stdout=f,stderr=subprocess.STDOUT)
if run.returncode:raise SystemExit(f'HELD: preparation failed, see {name}-prepare.log')
print('Prepared',name,graph.stat().st_size,flush=True)
