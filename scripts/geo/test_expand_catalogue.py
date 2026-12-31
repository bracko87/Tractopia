import copy, unittest
from expand_catalogue import seam_graph,seam_candidates,retain_unique

def fragment(country,region,x,y,city,way,reverse=True):
    points={str(n):[10+n*.01,50] for n in (x,y)}
    directions=[(x,y),(y,x)] if reverse else [(x,y)]
    return {"world":"eu","country":country,"region":region,"status":"candidate-only","source":{"sha256":str(way)},
            "junctions":points,"coordinates":points,
            "edges":[{"id":f"{way}:{a}:{b}","way":way,"from":a,"to":b,"nodes":[a,b],"distance_m":800} for a,b in directions],
            "turn_restrictions":[],"facility_candidates":[],
            "catalogue_cities":[{"city_id":str(city),"name":f"C{city}","coordinate":points[str(x if city==1 else y)],"candidate_road_node":x if city==1 else y,"candidate_distance_m":20}]}
def cat():
    return {"worlds":[{"world":"eu","kind":"local-diagnostic-inactive-candidates","cities":[{"id":"1","country":"DE","region":"DE.01"},{"id":"2","country":"FR","region":"FR.01"}]}]}
class ExpandTest(unittest.TestCase):
    def test_exact_common_node_required(self):
        a,b=fragment("DE","A",1,2,1,10),fragment("FR","B",2,3,2,20)
        graph,pack,info=seam_candidates(a,b,cat())
        self.assertEqual(info["shared_junctions"],1)
        self.assertEqual(len(pack["corridors"]),2)
        self.assertEqual(pack["corridors"][0]["road_anchor_distance_m"],1600)
        self.assertFalse(pack["corridors"][0]["road_reviewed"])
        b=fragment("FR","B",4,3,2,20)
        b["coordinates"]["4"]=b["junctions"]["4"]=a["coordinates"]["2"]
        self.assertIsNone(seam_graph(a,b))
    def test_snapshot_conflict_held(self):
        a,b=fragment("DE","A",1,2,1,10),fragment("FR","B",2,3,2,20)
        b["coordinates"]["2"]=b["junctions"]["2"]=[10.02,50.001]
        self.assertIsNone(seam_graph(a,b))
    def test_turn_restriction_and_directions(self):
        a,b=fragment("DE","A",1,2,1,10),fragment("FR","B",2,3,2,20,False)
        a["turn_restrictions"]=[(10,2,20,"no_straight_on")]
        _,pack,_=seam_candidates(a,b,cat())
        self.assertEqual(len(pack["corridors"]),0)
    def test_world_isolation(self):
        a,b=fragment("DE","A",1,2,1,10),fragment("FR","B",2,3,2,20)
        b["world"]="na"
        with self.assertRaises(ValueError):seam_graph(a,b)
    def test_cumulative_no_duplicate(self):
        a,b=fragment("DE","A",1,2,1,10),fragment("FR","B",2,3,2,20)
        _,pack,_=seam_candidates(a,b,cat())
        seen=set();first,held=retain_unique(pack,seen)
        self.assertEqual((len(first["corridors"]),held),(2,0))
        second,held=retain_unique(copy.deepcopy(pack),seen)
        self.assertEqual((len(second["corridors"]),held),(0,2))
if __name__=="__main__":unittest.main()
