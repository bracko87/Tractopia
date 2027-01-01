"""Bounded multi-way access selection using exact OSM nodes and cached extracts."""
import collections,hashlib,heapq,math
from prepare_osm import distance,directions,access,demand,ALLOW
from select_access_ways import connected_road_vertices,CLASSES,MAX_REFS
from recover_access import Spatial,ANCHOR_RADIUS_M
MAX_PATH=6000
MAX_WAYS=8
MAX_FULL_LENGTH=12000
MAX_LOCAL_NODES=1800000
MAX_LOCAL_WAYS=120000
CELL=.025

def local_cells(targets):
    cells=set()
    for x,y in targets.values():
        rx=math.ceil(8600/(111000*CELL*max(.05,math.cos(math.radians(y)))))+1
        ry=math.ceil(8600/(111000*CELL))+1
        i,j=math.floor(x/CELL),math.floor(y/CELL)
        cells.update((a,b) for a in range(i-rx,i+rx+1) for b in range(j-ry,j+ry+1))
    return cells

def choose(coords,ways,base,core,target_xy):
    """Shortest connector chain from exact core, cap total path and retained ways."""
    adj=collections.defaultdict(list);lengths={}
    for w,(cls,refs) in ways.items():
        seg=[distance(coords[a],coords[b]) for a,b in zip(refs,refs[1:])]
        total=sum(seg)
        if not 0<total<=MAX_PATH or any(d<=0 for d in seg):continue
        lengths[w]=total
        for a,b,d in zip(refs,refs[1:],seg):
            adj[a].append((b,w,d));adj[b].append((a,w,d))
    # Multi-source Dijkstra; search visits only vertices within six km of the core.
    roots=sorted(set(adj)&core);scores={n:0.0 for n in roots};prev={};q=[(0.0,n) for n in roots];heapq.heapify(q)
    while q:
        d,n=heapq.heappop(q)
        if scores.get(n)!=d:continue
        for b,w,l in adj[n]:
            nd=d+l
            if nd<=MAX_PATH and nd<scores.get(b,math.inf):
                scores[b]=nd;prev[b]=(n,w);heapq.heappush(q,(nd,b))
    reachable={n:coords[n] for n in prev if n not in base};spatial=Spatial(reachable)
    selected={};used=set();occupied=set()
    for cid,xy in sorted(target_xy.items()):
        for off,n in spatial.near(xy):
            if n in occupied:continue
            path=[];cur=n
            while cur in prev:
                p,w=prev[cur];path.append((p,cur,w));cur=p
            ws=sorted({w for _,_,w in path})
            if len(ws)>MAX_WAYS or sum(lengths[w] for w in ws)>MAX_FULL_LENGTH:continue
            if cur not in core or not ws:continue
            selected[cid]={'anchor':n,'join':cur,'ways':ws,'way':path[0][2],'path':list(reversed(path)),'path_length_m':round(scores[n]),'full_way_length_m':round(sum(lengths[w] for w in ws)),'anchor_distance_m':round(off)}
            occupied.add(n);used.update(ws);break
    return selected,used,len(reachable)

def select_multi(path,graph,targets,bounds,expected_digest,covered):
    import osmium
    with open(path,'rb') as f:actual=hashlib.file_digest(f,'sha256').hexdigest()
    demand(actual==expected_digest==graph['source']['sha256'],'Cached source digest mismatch')
    demand(len(targets)<=100,'Target limit exceeded')
    base={int(n):xy for n,xy in graph['coordinates'].items()}
    core=connected_road_vertices(graph,covered)
    target_xy={str(c['id']):[c['lon'],c['lat']] for c in targets};cells=local_cells(target_xy)
    coords={};blocked=set();ways={};restricted=set()
    base_ways={e['way'] for e in graph['edges']}
    class Scan(osmium.SimpleHandler):
        def node(self,n):
            t=dict(n.tags)
            if (t.get('barrier') and t.get('hgv') not in ALLOW) or not access(t) or any(k.endswith(':conditional') or k.split(':')[0] in ('maxweight','maxweightrating','maxheight','maxwidth','maxlength','maxaxleload','hazmat') for k in t):
                demand(len(blocked)<1000000,'Blocked node limit exceeded');blocked.add(n.id)
        def way(self,w):
            t=dict(w.tags)
            if w.id in base_ways or t.get('highway') not in CLASSES or directions(t)[0]!=(1,-1) or not 2<=len(w.nodes)<=MAX_REFS:return
            first=w.nodes[0].location
            if not first.valid() or (math.floor(first.lon/CELL),math.floor(first.lat/CELL)) not in cells:return
            refs=[];pairs={}
            for n in w.nodes:
                if not n.location.valid() or n.ref in blocked or n.ref in pairs:return
                x,y=n.location.lon,n.location.lat
                if (math.floor(x/CELL),math.floor(y/CELL)) not in cells or not(bounds[0]<=x<=bounds[2] and bounds[1]<=y<=bounds[3]) or (n.ref in base and base[n.ref]!=[x,y]):return
                refs.append(n.ref);pairs[n.ref]=[x,y]
            if sum(distance(pairs[a],pairs[b]) for a,b in zip(refs,refs[1:]))>MAX_PATH:return
            demand(len(ways)<MAX_LOCAL_WAYS and len(coords)+len(pairs)<=MAX_LOCAL_NODES,'Local road cache limit exceeded')
            ways[w.id]=(t['highway'],refs);coords.update(pairs)
        def relation(self,r):
            if r.tags.get('type','').startswith('restriction'):restricted.update(m.ref for m in r.members if m.type=='w' and m.ref in ways)
    # Exact temporary on-disk node index; no all-node Python dictionary or persistent source copy.
    import tempfile,pathlib
    with tempfile.TemporaryDirectory(prefix='geo46-index-',dir='geo00846') as d:
        Scan().apply_file(str(path),locations=True,idx='sparse_file_array,'+str(pathlib.Path(d)/'locations'),filters=[osmium.filter.EmptyTagFilter(),osmium.filter.TagFilter(*[('highway',c) for c in sorted(CLASSES)]).enable_for(osmium.osm.WAY)])
    print('Local road vertices',len(coords),flush=True)
    for w in restricted:ways.pop(w,None)
    print('Local unrestricted ways',len(ways),'restriction ways excluded',len(restricted),flush=True)
    selected,used,reachable=choose(coords,ways,base,core,target_xy)
    return {'status':'selection-only','source_sha256':actual,'target_count':len(targets),'selected':selected,'selected_way_count':len(used),'scored_options':reachable,'max_path_m':MAX_PATH,'max_ways_per_city':MAX_WAYS,'max_full_way_length_m':MAX_FULL_LENGTH,'max_city_offset_m':ANCHOR_RADIUS_M,'reference_count':len(coords),'ways':{w:{'class':ways[w][0],'nodes':ways[w][1]} for w in sorted(used)},'coordinates':{n:coords[n] for w in used for n in ways[w][1]}}
