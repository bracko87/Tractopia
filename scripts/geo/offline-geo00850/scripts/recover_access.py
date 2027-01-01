"""Bounded, offline city access recovery on real retained road junctions.

A candidate is only an additional directed path to an already covered city, using
an exact previously retained endpoint. No straight-line road or activation.
"""
import collections, math, heapq
from prepare_osm import distance, demand, search_index
from connect_catalogue import build_corridor, connectivity
from actual_catalogue import verify_pack

ANCHOR_RADIUS_M=2500
MAX_TARGET_ANCHORS=3
MAX_NEIGHBORS=3
MAX_ROUTE_M=150_000
MAX_NEIGHBOR_M=100_000
MAX_TARGETS=100

class Spatial:
    def __init__(self,coords):
        self.coords=coords;self.cells=collections.defaultdict(list);self.size=.025
        for n,(x,y) in coords.items():self.cells[(math.floor(x/self.size),math.floor(y/self.size))].append(n)
    def near(self,xy,radius=ANCHOR_RADIUS_M):
        x,y=xy;s=self.size;rx=math.ceil(radius/(111000*s*max(.05,math.cos(math.radians(y)))))+1;ry=math.ceil(radius/(111000*s))+1;cx,cy=math.floor(x/s),math.floor(y/s)
        candidates=[]
        for i in range(cx-rx,cx+rx+1):
            for j in range(cy-ry,cy+ry+1):
                for n in self.cells.get((i,j),()):
                    d=distance(xy,self.coords[n])
                    if d<=radius:candidates.append((d,n))
        return sorted(candidates)

def bounded_route(nodes,prepared,start,end,limit=MAX_ROUTE_M):
    if start==end or start not in nodes or end not in nodes:return None
    adj,rules=prepared;origin=(start,0);scores={origin:0};prev={}
    # A positive integer-rounded source segment is at least half the exact
    # geodesic distance of its endpoints. This conservative straight-line
    # lower bound prunes only paths incapable of meeting the route cap.
    heur={end:0.0}
    def h(n):
        if n not in heur:heur[n]=0.5*distance(nodes[n],nodes[end])
        return heur[n]
    q=[(h(start),0,start,0)]
    while q:
        _,d,node,incoming=heapq.heappop(q);state=(node,incoming)
        if scores.get(state)!=d:continue
        if node==end:
            path=[]
            while state!=origin:
                state,e=prev[state];path.append(e)
            return {'distance_m':d,'edge_ids':[e['id'] for e in reversed(path)],'from_road_node':start,'to_road_node':end}
        for e in adj.get(node,()):
            if any((r.startswith('no_') and e['way']==tw) or (r.startswith('only_') and e['way']!=tw) for tw,r in rules.get((node,incoming),())):continue
            nd=d+e['distance_m'];nxt=(e['to'],e['way']);cost=nd+h(e['to'])
            if cost<=limit and nd<scores.get(nxt,math.inf):scores[nxt]=nd;prev[nxt]=(state,e);heapq.heappush(q,(cost,nd,*nxt))
    return None

def recover(graph,catalogue,targets,covered,required_ways=(), target_anchors=None):
    demand(graph.get('status')=='candidate-only' and len(targets)<=MAX_TARGETS,'Invalid bounded access review')
    world=next(w for w in catalogue['worlds'] if w['world']==graph['world']);city={c['id']:c for c in world['cities']};nodes={int(k):v for k,v in graph['junctions'].items()};edges=graph['edges'];index={e['id']:e for e in edges};prepared=search_index(edges,graph['turn_restrictions']);spatial=Spatial(nodes);parent={n:n for n in nodes}
    def root(n):
        while parent[n]!=n:parent[n]=parent[parent[n]];n=parent[n]
        return n
    for e in edges:parent[root(e['from'])]=root(e['to'])
    def item(cid,n):
        c=city[cid];xy=[c['lon'],c['lat']];return {'city_id':cid,'name':c['name'],'country':c['country'],'region':c['region'],'coordinate':xy,'candidate_road_node':n,'candidate_distance_m':round(distance(xy,nodes[n])),'access_verified':False}
    bycomp=collections.defaultdict(list);occupied=set();target_keys=set(targets);demand(len(target_keys)==len(targets),'Duplicate target')
    for cid,anchors in covered.items():
        if cid not in city or cid in target_keys or city[cid]['country']!=graph['country']:continue
        valid=[]
        for a in anchors:
            n=a['node']
            if n in nodes and nodes[n]==a['coordinate']:
                d=distance([city[cid]['lon'],city[cid]['lat']],nodes[n])
                if d<=ANCHOR_RADIUS_M:valid.append((d,n));occupied.add(n)
        if valid:
            _,n=min(valid);bycomp[root(n)].append((cid,n))
    # Reject shared neighbor anchors so no two covered cities claim the same attachment within this review.
    owners=collections.defaultdict(set)
    for v in bycomp.values():
        for cid,n in v:owners[n].add(cid)
    for k in bycomp:bycomp[k]=[(c,n) for c,n in bycomp[k] if len(owners[n])==1]
    by_target=required_ways if isinstance(required_ways,dict) else None
    required=set(by_target.values()) if by_target is not None else set(required_ways);incident=collections.defaultdict(set)
    if required:
        for e in edges:
            if e['way'] in required:incident[e['from']].add(e['way']);incident[e['to']].add(e['way'])
    corridors=[];records={};held=[];attempts=0
    for cid in sorted(target_keys):
        demand(cid in city and city[cid]['country']==graph['country'],'Target country or city mismatch')
        wanted={by_target[cid]} if by_target is not None else required
        xy=[city[cid]['lon'],city[cid]['lat']];cands=[(d,n) for d,n in spatial.near(xy) if (target_anchors is None or n==target_anchors.get(cid)) and n not in occupied and bycomp.get(root(n)) and (not wanted or bool(incident[n]&wanted))]
        accepted=[]
        for _,n in cands[:MAX_TARGET_ANCHORS]:
            neighbors=sorted((distance(xy,[city[b]['lon'],city[b]['lat']]),b,m) for b,m in bycomp[root(n)] if b!=cid and m!=n);unique=set()
            for dist,b,m in neighbors:
                if dist>MAX_NEIGHBOR_M or len(unique)>=MAX_NEIGHBORS:break
                if b in unique:continue
                unique.add(b);attempts+=1;added=[];a=item(cid,n);other=item(b,m)
                for u,v in [(a,other),(other,a)]:
                    route=bounded_route(nodes,prepared,u['candidate_road_node'],v['candidate_road_node'])
                    if not route or (wanted and not any(index[e]['way'] in wanted for e in route['edge_ids'])):continue
                    try:added.append(build_corridor(graph,route,u,v,index))
                    except ValueError:continue
                if added:
                    accepted=added;records[cid]=a;records[b]=other;occupied.add(n);break
            if accepted:break
        if accepted:corridors.extend(accepted)
        else:held.append({'city_id':cid,'reason':'no-bounded-source-route-to-existing-anchor'})
    pack={'version':1,'status':'candidate-only','world':graph['world'],'country':graph['country'],'region':graph['region'],'source':graph['source'],'catalogue_kind':world['kind'],'cities':list(records.values()),'corridors':corridors,'unresolved_anchors':held,'held':[],'audit':connectivity(list(records.values()),corridors),'access_recovery':{'target_cities':len(targets),'attempted_pairs':attempts,'newly_linked_targets':len(targets)-len(held),'required_connector_way_count':len(required),'anchor_radius_m':ANCHOR_RADIUS_M,'max_route_m':MAX_ROUTE_M,'candidate_only':True}}
    pack['audit'].update({'directed_corridors':len(corridors),'selected_facility_records':sum(len(c['selected_facilities']) for c in corridors),'confirmed_city_connections':0,'activated':0})
    verify_pack(graph,pack);return pack
