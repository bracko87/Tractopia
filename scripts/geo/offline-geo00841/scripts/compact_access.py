"""Exact bounded connector selection; source nodes only, no full OSM location index."""
import collections,hashlib
from select_access_ways import *
from prepare_osm import compact,segment_distance,audit
def select_light(path,graph,targets,bounds,expected_digest,covered):
    import osmium
    with open(path,'rb') as f:actual=hashlib.file_digest(f,'sha256').hexdigest()
    demand(actual==expected_digest==graph['source']['sha256'],'Cached source digest mismatch')
    demand(len(targets)<=50,'Target limit exceeded')
    base={int(n):xy for n,xy in graph['coordinates'].items()}
    core=connected_road_vertices(graph,covered)
    target_xy={str(c['id']):[c['lon'],c['lat']] for c in targets};spatial=Spatial(target_xy)
    core_spatial=Spatial({n:base[n] for n in core})
    nearby={n for xy in target_xy.values() for _,n in core_spatial.near(xy,MAX_WAY_M+ANCHOR_RADIUS_M+10)}
    candidates={};ids=set()
    class Ways(osmium.SimpleHandler):
        def way(self,w):
            t=dict(w.tags)
            if t.get('highway') not in CLASSES or directions(t)[0]!=(1,-1) or not 2<=len(w.nodes)<=MAX_REFS:return
            refs=[n.ref for n in w.nodes]
            if not any(n in nearby for n in refs):return
            candidates[w.id]=(t['highway'],refs);ids.update(refs)
    f=osmium.filter.TagFilter(*[('highway',c) for c in sorted(CLASSES)])
    Ways().apply_file(str(path),locations=False,filters=[osmium.filter.EntityFilter(osmium.osm.WAY),f])
    print('Local connector ways',len(candidates),'node references',len(ids),flush=True)
    # No selected candidate way means no referenced coordinate or restriction can change the result.
    if not candidates:
        return {'status':'selection-only','source_sha256':actual,'target_count':len(targets),'selected':{},'selected_way_count':0,'scored_options':0,'core_road_vertices':len(core),'max_way_m':MAX_WAY_M,'max_city_offset_m':ANCHOR_RADIUS_M,'reference_count':0,'ways':{},'coordinates':{}}
    demand(len(ids)<=500000,'Local connector reference limit exceeded')
    coords={};blocked=set();restricted=set()
    class Nodes(osmium.SimpleHandler):
        def node(self,n):
            t=dict(n.tags)
            if (t.get('barrier') and t.get('hgv') not in ALLOW) or not access(t) or any(k.endswith(':conditional') or k.split(':')[0] in ('maxweight','maxweightrating','maxheight','maxwidth','maxlength','maxaxleload','hazmat') for k in t):blocked.add(n.id)
            if n.location.valid():coords[n.id]=[n.location.lon,n.location.lat]
        def relation(self,r):
            if r.tags.get('type','').startswith('restriction'):restricted.update(m.ref for m in r.members if m.type=='w' and m.ref in candidates)
    Nodes().apply_file(str(path),locations=False,filters=[osmium.filter.EntityFilter(osmium.osm.NODE|osmium.osm.RELATION),osmium.filter.IdFilter(ids).enable_for(osmium.osm.NODE)])
    options=collections.defaultdict(list);stats=collections.Counter()
    def inside(xy):return bounds[0]<=xy[0]<=bounds[2] and bounds[1]<=xy[1]<=bounds[3]
    for wid,(cls,refs) in candidates.items():
        if any(n not in coords or n in blocked or not inside(coords[n]) for n in refs):continue
        pairs=[(n,coords[n]) for n in refs]
        if any(n in base and base[n]!=xy for n,xy in pairs):continue
        for _,cid in spatial.near(pairs[0][1],MAX_WAY_M+ANCHOR_RADIUS_M):
            score=score_way(pairs,base,target_xy[cid],core)
            if score is None:continue
            d,l,n=score;options[cid]=sorted(options[cid]+[(d,l,wid,n,cls)])[:MAX_OPTIONS_PER_CITY];stats['scored_options']+=1
    selected={}
    for cid,opts in options.items():
        valid=[opt for opt in opts if opt[2] not in restricted]
        if valid:
            d,l,w,n,cls=valid[0];selected[cid]={'way':w,'anchor':n,'class':cls,'way_length_m':round(l),'anchor_distance_m':round(d)}
    used={v['way'] for v in selected.values()}
    return {'status':'selection-only','source_sha256':actual,'target_count':len(targets),'selected':selected,'selected_way_count':len(used),'scored_options':stats['scored_options'],'core_road_vertices':len(core),'max_way_m':MAX_WAY_M,'max_city_offset_m':ANCHOR_RADIUS_M,'reference_count':len(ids),'ways':{w:{'class':candidates[w][0],'nodes':candidates[w][1]} for w in sorted(used)},'coordinates':{n:coords[n] for w in used for n in candidates[w][1]}}
def overlay(graph,selection):
    """Split existing directed edges at exact joins in a separate graph; preserve base evidence."""
    demand(graph['source']['sha256']==selection['source_sha256'],'Source identity mismatch')
    base={int(n):xy for n,xy in graph['coordinates'].items()};coords=dict(base)
    added={int(n):xy for n,xy in selection['coordinates'].items()}
    demand(all(n not in base or base[n]==xy for n,xy in added.items()),'Source node mismatch')
    coords.update(added);joins=set(added)&set(base);anchors={v['anchor'] for v in selection['selected'].values()};nodes={int(n):xy for n,xy in graph['junctions'].items()}
    edges=[];used_ids=set()
    for e in graph['edges']:
        refs=e['nodes'];cuts=[0]+[i for i,n in enumerate(refs[1:-1],1) if n in joins]+[len(refs)-1]
        if len(cuts)==2:edges.append(e);used_ids.add(e['id']);continue
        for i,j in zip(cuts,cuts[1:]):
            path=refs[i:j+1];l=round(segment_distance(path,coords));demand(l>0,'Zero split distance')
            n={**e,'id':f"{e['id']}:access:{i}:{j}",'from':path[0],'to':path[-1],'nodes':path,'distance_m':l};edges.append(n);used_ids.add(n['id']);nodes[path[0]]=coords[path[0]];nodes[path[-1]]=coords[path[-1]]
    ways={int(w):(v['class'],(1,-1),v['nodes']) for w,v in selection['ways'].items()}
    demand(not (set(ways)&{e['way'] for e in graph['edges']}),'Connector overlaps prior way')
    n,e=compact(ways,coords,joins|anchors,graph['turn_restrictions'])
    demand(not any(x['id'] in used_ids for x in e),'Duplicate edge ID')
    nodes.update(n);edges.extend(e)
    return {**graph,'junctions':{str(k):v for k,v in nodes.items()},'coordinates':{str(k):v for k,v in coords.items()},'edges':edges,'audit':{**graph['audit'],**audit(nodes,edges),'access_overlay':True,'selected_connector_ways':len(ways)},'access_selection':selection}
