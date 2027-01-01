"""Bounded alternative exact junctions on unchanged source graph, never synthetic roads."""
import collections
from recover_access import Spatial,ANCHOR_RADIUS_M,bounded_route,MAX_ROUTE_M
from prepare_osm import distance,search_index,demand
from connect_catalogue import pair_candidates,build_corridor,connectivity
from actual_catalogue import verify_pack

def alternate(graph,catalogue,targets,covered):
    demand(graph['status']=='candidate-only' and len(targets)<=100,'Invalid bounded review')
    w=next(x for x in catalogue['worlds'] if x['world']==graph['world']);city={c['id']:c for c in w['cities']};nodes={int(k):v for k,v in graph['junctions'].items()};edges=graph['edges'];sp=Spatial(nodes);parent={n:n for n in nodes}
    def root(n):
        while parent[n]!=n:parent[n]=parent[parent[n]];n=parent[n]
        return n
    for e in edges:parent[root(e['from'])]=root(e['to'])
    def xy(cid):return [city[cid]['lon'],city[cid]['lat']]
    targets=set(targets)-set(covered);demand(all(cid in city and city[cid]['country']==graph['country'] for cid in targets),'Cross-country target')
    anchors={};occupied=set();component_cities=collections.defaultdict(set);component_seeds=collections.defaultdict(set);options={}
    for cid,points in sorted(covered.items()):
        if cid not in city or city[cid]['country']!=graph['country']:continue
        valid=sorted((distance(xy(cid),nodes[a['node']]),a['node']) for a in points if a['node'] in nodes and nodes[a['node']]==a['coordinate'] and distance(xy(cid),nodes[a['node']])<=ANCHOR_RADIUS_M)
        if valid and valid[0][1] not in occupied:
            _,n=valid[0];anchors[cid]=n;occupied.add(n);component_cities[root(n)].add(cid);component_seeds[root(n)].add(cid)
    for cid in sorted(targets):
        opts={}
        # Per component retain at most three actual junctions; no synthetic attachment.
        for d,n in sp.near(xy(cid)):
            if n in occupied:continue
            c=root(n);opts.setdefault(c,[])
            if len(opts[c])<3:opts[c].append((d,n))
        options[cid]=opts
        for c in opts:component_cities[c].add(cid)
    for cid in sorted(targets,key=lambda k:(len(options[k]),k)):
        opts=[(-len(component_seeds[c]),-len(component_cities[c]),d,n) for c,values in options[cid].items() if len(component_cities[c])>=2 for d,n in values if n not in occupied]
        if opts:
            _,_,_,n=min(opts);anchors[cid]=n;occupied.add(n)
    pairs=pair_candidates(nodes,edges,anchors) if targets.intersection(anchors) else [];idx={e['id']:e for e in edges};prepared=search_index(edges,graph['turn_restrictions']);corridors=[];items={};degree=collections.Counter();attempted=0
    def item(cid):
        c=city[cid];n=anchors[cid];return {'city_id':cid,'name':c['name'],'country':c['country'],'region':c.get('region'),'coordinate':xy(cid),'candidate_road_node':n,'candidate_distance_m':round(distance(xy(cid),nodes[n])),'access_verified':False}
    for d,a,b in pairs:
        if (a not in targets and b not in targets) or d>MAX_ROUTE_M or (degree[a]>=2 and degree[b]>=2):continue
        attempted+=1;added=[]
        for u,v in ((a,b),(b,a)):
            route=bounded_route(nodes,prepared,anchors[u],anchors[v])
            if route:
                try:added.append(build_corridor(graph,route,item(u),item(v),idx))
                except ValueError:pass
        if added:
            corridors.extend(added);items[a]=item(a);items[b]=item(b);degree[a]+=1;degree[b]+=1
    p={'version':1,'status':'candidate-only','world':graph['world'],'country':graph['country'],'region':graph['region'],'source':graph['source'],'catalogue_kind':w['kind'],'cities':list(items.values()),'corridors':corridors,'unresolved_anchors':[],'held':[],'audit':connectivity(list(items.values()),corridors),'alternate_anchor_review':{'target_cities':len(targets),'linked_targets':len(set(items)&targets),'attempted_pairs':attempted,'max_city_offset_m':ANCHOR_RADIUS_M,'max_route_m':MAX_ROUTE_M,'existing_anchors_preserved':True}}
    p['audit'].update({'directed_corridors':len(corridors),'selected_facility_records':sum(len(c['selected_facilities']) for c in corridors),'confirmed_city_connections':0,'activated':0})
    verify_pack(graph,p);return p
