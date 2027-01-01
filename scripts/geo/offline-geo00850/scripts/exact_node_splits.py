"""Promote existing retained road shape nodes to alternate candidate junctions.
No new ways, roads, geometry, access rules, or city-offset tolerance.
"""
from recover_access import Spatial,ANCHOR_RADIUS_M
from prepare_osm import segment_distance,demand,audit
def choose_splits(graph,targets,covered):
    coords={int(n):xy for n,xy in graph['coordinates'].items()}
    junctions={int(n) for n in graph['junctions']}
    sp=Spatial({n:xy for n,xy in coords.items() if n not in junctions})
    reserved={a['node'] for v in covered.values() for a in v}
    selected={}
    for c in sorted(targets,key=lambda x:x['id']):
        xy=[c['lon'],c['lat']]
        nodes=[n for _,n in sp.near(xy,ANCHOR_RADIUS_M) if n not in reserved][:4]
        if nodes:selected[c['id']]=nodes;reserved.update(nodes)
    return selected
def split(graph,selected):
    coords={int(n):xy for n,xy in graph['coordinates'].items()}
    junctions={int(n):xy for n,xy in graph['junctions'].items()}
    wanted={n for ns in selected.values() for n in ns}
    demand(wanted<=set(coords) and not wanted&set(junctions),'Split must be an existing interior source node')
    edges=[];seen=set()
    for e in graph['edges']:
        refs=e['nodes'];cuts=[0]+[i for i,n in enumerate(refs[1:-1],1) if n in wanted]+[len(refs)-1]
        if len(cuts)==2:edges.append(e);continue
        lengths=[round(segment_distance(refs[i:j+1],coords)) for i,j in zip(cuts,cuts[1:])]
        # Do not introduce zero-length edge or same-node loop through a split.
        if any(l<=0 or refs[i]==refs[j] for (i,j),l in zip(zip(cuts,cuts[1:]),lengths)):
            edges.append(e);continue
        for (i,j),l in zip(zip(cuts,cuts[1:]),lengths):
            a,b=refs[i],refs[j];edges.append({**e,'id':f"{e['id']}:node:{i}:{j}",'from':a,'to':b,'nodes':refs[i:j+1],'distance_m':l});junctions[a]=coords[a];junctions[b]=coords[b];seen.update((a,b))
    demand(len({e['id'] for e in edges})==len(edges),'Duplicate edge ID')
    # Geometry and way-level turn rules are retained exactly.
    return {**graph,'junctions':{str(k):v for k,v in junctions.items()},'edges':edges,'audit':{**graph['audit'],**audit(junctions,edges),'exact_shape_node_splits':len(wanted&seen)},'exact_node_split_selection':selected}
