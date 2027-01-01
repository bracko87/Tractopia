import copy, unittest
from profile_seams import merge,baseline_anchors,routes

def graph(label,profile="8"):
    node1,node2=(1,2) if label=="a" else (2,3)
    way=101 if label=="a" else 102
    coords={"1":[20,52],"2":[20.01,52],"3":[20.02,52]}
    nodes={str(n):coords[str(n)] for n in (node1,node2)}
    return {"version":1,"status":"profile-candidate-only","world":"eu","country":"PL","region":label,"source":{"sha256":label*64,"snapshot":"same"},"junctions":nodes,"coordinates":nodes,"edges":[{"id":f"{way}:1:1","way":way,"from":node1,"to":node2,"class":"primary","distance_m":700,"nodes":[node1,node2]}],"turn_restrictions":[],"facility_candidates":[],"pilot_profile":{"maximum_loaded_axle_t":profile,"synthetic_test_profile":True,"unknown_vehicle_eligible":False},"pilot_admitted_ways":{str(way):{"maxaxleload":"10","directions":[1]}}}
class Tests(unittest.TestCase):
    def test_exact_join_and_isolation(self):
        g,r=merge(graph("a"),graph("b"))
        self.assertEqual(r["shared_junctions"],1)
        self.assertEqual(g["status"],"profile-candidate-only")
        self.assertEqual({e["exclusive_source"] for e in g["edges"]},{"a","b"})
        self.assertEqual(set(g["pilot_admitted_ways"]),{"101","102"})
    def test_profile_and_snapshot_difference(self):
        a,b=graph("a"),graph("b","11.5")
        with self.assertRaises(ValueError):merge(a,b)
        b=graph("b");b["source"]["snapshot"]="different"
        with self.assertRaises(ValueError):merge(a,b)
    def test_coordinate_conflict(self):
        a,b=graph("a"),graph("b");b["coordinates"]["2"]=[21,52]
        self.assertIsNone(merge(a,b)[0])
    def test_same_way_evidence_conflict(self):
        a,b=graph("a"),graph("b");b["edges"][0]["way"]=101;b["pilot_admitted_ways"]={"101":{"maxaxleload":"8","directions":[1]}}
        with self.assertRaises(ValueError):merge(a,b)
    def test_incompatible_edge_rejected(self):
        a,b=graph("a"),graph("b");b["pilot_admitted_ways"]["102"]["maxaxleload"]="7"
        with self.assertRaises(ValueError):merge(a,b)
    def test_exact_baseline_anchors(self):
        g,_=merge(graph("a"),graph("b"))
        real={"c":{"id":"c","name":"C","country":"PL","region":"PL.X","lat":52,"lon":20.02}}
        self.assertFalse(baseline_anchors({"c":[{"node":3,"coordinate":[20.03,52]}]},real,g))
        self.assertIn("c",baseline_anchors({"c":[{"node":3,"coordinate":[20.02,52]}]},real,g))
if __name__=="__main__":unittest.main()
