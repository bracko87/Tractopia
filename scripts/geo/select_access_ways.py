"""Conservative one-way-ID-per-city access-road selection from a cached OSM extract.

A selected *way* must support both driving directions, be at most 6 km long,
touch the retained graph through an identical OSM node and coordinate, and
contain a different node no more than 2.5 km from the catalogue city. The full
source is re-prepared and every resulting directed route independently replayed.
No residential/service ways, geometric intersections, or automatic activation.
"""
import collections, hashlib, math
from prepare_osm import distance, directions, access, demand, ALLOW
from recover_access import Spatial, ANCHOR_RADIUS_M

CLASSES={'tertiary','tertiary_link','unclassified'}
MAX_WAY_M=6000
MAX_REFS=1000
MAX_OPTIONS_PER_CITY=12

def score_way(refs,base,city_xy,core=None):
    if not 2<=len(refs)<=MAX_REFS or len({n for n,_ in refs})!=len(refs):return None
    if core is None:core=base
    if not any(n in core and base[n]==xy for n,xy in refs):return None
    length=sum(distance(a[1],b[1]) for a,b in zip(refs,refs[1:]))
    if not 0<length<=MAX_WAY_M:return None
    near=[(distance(city_xy,xy),n) for n,xy in refs if n not in base]
    if not near:return None
    d,n=min(near)
    if d>ANCHOR_RADIUS_M:return None
    return (d,length,n)

def connected_road_vertices(graph,covered):
    """Only prior road components containing an exact covered city endpoint."""
    nodes={int(k):v for k,v in graph['junctions'].items()};parent={n:n for n in nodes}
    def root(n):
        while parent[n]!=n:parent[n]=parent[parent[n]];n=parent[n]
        return n
    for e in graph['edges']:parent[root(e['from'])]=root(e['to'])
    core_roots={root(a['node']) for v in covered.values() for a in v if a['node'] in nodes and a['coordinate']==nodes[a['node']]}
    return {n for e in graph['edges'] if root(e['from']) in core_roots for n in e['nodes']}

def select(path,graph,targets,bounds,expected_digest,covered):
    import osmium
    with open(path,'rb') as f:actual=hashlib.file_digest(f,'sha256').hexdigest()
    demand(actual==expected_digest==graph['source']['sha256'],'Cached source digest mismatch')
    demand(len(targets)<=100,'Target limit exceeded')
    base={int(n):xy for n,xy in graph['coordinates'].items()}
    core=connected_road_vertices(graph,covered)
    targets={str(c['id']):[c['lon'],c['lat']] for c in targets}
    spatial=Spatial(targets);options=collections.defaultdict(list);blocked=set();restricted=set();stats=collections.Counter()
    def inside(xy):return bounds[0]<=xy[0]<=bounds[2] and bounds[1]<=xy[1]<=bounds[3]
    class Handler(osmium.SimpleHandler):
        def node(self,n):
            t=dict(n.tags)
            if (t.get('barrier') and t.get('hgv') not in ALLOW) or not access(t) or any(k.endswith(':conditional') or k.split(':')[0] in ('maxweight','maxweightrating','maxheight','maxwidth','maxlength','maxaxleload','hazmat') for k in t):blocked.add(n.id)
        def way(self,w):
            t=dict(w.tags)
            if t.get('highway') not in CLASSES or directions(t)[0]!=(1,-1):return
            if len(w.nodes)>MAX_REFS or not 2<=len(w.nodes):return
            if not any(n.ref in core for n in w.nodes):return
            refs=[(n.ref,[n.location.lon,n.location.lat]) for n in w.nodes if n.location.valid()]
            if len(refs)!=len(w.nodes) or any(n in blocked or not inside(xy) for n,xy in refs):return
            # A 6 km way must begin within 8.5 km of a target that it can reach.
            for _,cid in spatial.near(refs[0][1],MAX_WAY_M+ANCHOR_RADIUS_M):
                score=score_way(refs,base,targets[cid],core)
                if score is None:continue
                d,length,n=score;options[cid].append((d,length,int(w.id),n,t['highway']))
                options[cid]=sorted(options[cid])[:MAX_OPTIONS_PER_CITY];stats['scored_options']+=1
        def relation(self,r):
            if r.tags.get('type','').startswith('restriction'):restricted.update(m.ref for m in r.members if m.type=='w')
    h=Handler();h.apply_file(str(path),locations=True,idx='flex_mem',filters=[osmium.filter.EmptyTagFilter(),osmium.filter.TagFilter(*[('highway',c) for c in sorted(CLASSES)]).enable_for(osmium.osm.WAY)])
    selected={}
    for cid,opts in options.items():
        valid=[opt for opt in opts if opt[2] not in restricted]
        if valid:
            d,l,w,n,cls=valid[0];selected[cid]={'way':w,'anchor':n,'class':cls,'way_length_m':round(l),'anchor_distance_m':round(d)}
    return {'status':'selection-only','source_sha256':actual,'target_count':len(targets),'selected':selected,'selected_way_count':len({v['way'] for v in selected.values()}),'scored_options':stats['scored_options'],'core_road_vertices':len(core),'max_way_m':MAX_WAY_M,'max_city_offset_m':ANCHOR_RADIUS_M}
