"""Resume a timed-out source only with exact matching ETag and Content-Range."""
import json,pathlib,subprocess,re,sys,hashlib,os
import osmium
r=pathlib.Path('geo00833');name=sys.argv[1];g=next(x for x in json.load(open(r/'manifest.json'))['selected'] if x['file_stem']==name)
tmp=r/'sources'/(name+'.part');headers=r/'sources'/(name+'-headers.txt');raw=r/'sources'/(name+'.osm.pbf');rec=r/'sources'/(name+'-receipt.json');graph=r/'graphs'/(name+'-candidates.json')
def parse(path):
 h={};status=''
 for line in path.read_text().splitlines():
  if line.startswith('HTTP/'):status=line;h={}
  elif ':' in line:
   k,v=line.split(':',1);h[k.lower()]=v.strip()
 return status,h
status,h=parse(headers);size=tmp.stat().st_size;total=int(h.get('content-length','0'))
assert re.match(r'HTTP/\S+ 200(?: |$)',status) and total==g['source_bytes'] and 0<size<total and h.get('etag','').startswith('"') and not raw.exists() and not graph.exists()
tail=r/'sources'/(name+'.resume-part');hdr=r/'sources'/(name+'-resume-headers.txt')
url='https://download.geofabrik.de/north-america/canada/manitoba/manitoba-261231.osm.pbf?range-start='+str(size)
c=subprocess.run(['curl','-fLsS','--max-time','35','--max-filesize',str(total-size),'-H','If-Range: '+h['etag'],'--range',str(size)+'-','-D',str(hdr),url,'-o',str(tail)])
status2,h2=parse(hdr)
assert c.returncode==0 and re.match(r'HTTP/\S+ 206(?: |$)',status2) and h2.get('etag')==h['etag'] and h2.get('content-range')==f'bytes {size}-{total-1}/{total}' and int(h2.get('content-length','0'))==total-size and tail.stat().st_size==total-size,"Resume source identity/length not confirmed"
# Merge into a new path only after validation; retain original partial bytes.
import shutil
full=r/'sources'/(name+'.complete')
with full.open('xb') as o:
 for p in (tmp,tail):
  with p.open('rb') as i:shutil.copyfileobj(i,o)
assert full.stat().st_size==total
reader=osmium.io.Reader(osmium.io.File(str(full),'pbf'))
try:header=reader.header();stamp=header.get('osmosis_replication_timestamp');base=header.get('osmosis_replication_base_url')
finally:reader.close()
assert stamp and base and base.startswith('https://download.geofabrik.de/')
full.rename(raw);rec.write_text(json.dumps({'source_url':g['url'],'received_bytes':total,'planned_bytes':total,'get_content_length':total,'etag':h['etag'],'last_modified':h.get('last-modified'),'snapshot':stamp,'replication_base_url':base,'sha256':hashlib.file_digest(raw.open('rb'),'sha256').hexdigest(),'status':'complete-source','resume_verified':True,'initial_bytes':size},indent=2))
print('Source ready',name,total,stamp,flush=True)
cmd=[sys.executable,str(r/'scripts/prepare_osm.py'),'--source',str(raw),'--source-url',g['url'],'--world',g['world'],'--country',g['country'],'--region',g['region'],'--catalogue',str(r/(g['world']+'-catalogue.json')),'--major-secondary','--source-plan-batch','--bounds',*map(str,g['bounds']),'--out',str(graph)]
with (r/'logs'/(name+'-prepare.log')).open('w') as f:run=subprocess.run(cmd,stdout=f,stderr=subprocess.STDOUT)
assert run.returncode==0
print('Prepared',name,graph.stat().st_size,flush=True)
