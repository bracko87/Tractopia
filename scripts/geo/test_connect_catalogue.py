import unittest
from connect_catalogue import connect,pair_candidates
def graph(directions=(1,-1)):
    nodes={str(i):[10+i*.01,50] for i in range(1,5)}
    edges=[]
    for a in range(1,4):
        for d in directions:
            x,y=(a,a+1) if d==1 else (a+1,a)
            edges.append({"id":f"{x}-{y}","way":a,"from":x,"to":y,"distance_m":800,"nodes":[x,y]})
    return {"version":1,"status":"candidate-only","world":"eu","country":"DE","region":"Fixture","source":{"sha256":"fixture"},"junctions":nodes,"coordinates":nodes,"edges":edges,"turn_restrictions":[],"facility_candidates":[]}
def catalogue():
    return {"world":"eu","cities":[{"id":str(i),"name":f"C{i}","country":"DE","lat":50,"lon":10+i*.01} for i in range(1,5)]}
class CityConnectionTests(unittest.TestCase):
    def test_sparse_connected_chain(self):
        r=connect(graph(),catalogue());a=r["audit"]
        self.assertEqual(a["directed_corridors"],6);self.assertEqual(a["cities_with_both_directions"],4);self.assertEqual(a["roundtrip_at_largest_anchor"],4)
        self.assertEqual(a["confirmed_city_connections"],0);self.assertTrue(all(not c["road_reviewed"] for c in r["corridors"]))
    def test_one_way_and_missing_no_fabricated_link(self):
        r=connect(graph((1,)),catalogue());self.assertEqual(r["audit"]["directed_corridors"],3);self.assertEqual(r["audit"]["roundtrip_at_largest_anchor"],1)
        self.assertEqual(len(r["held"]),3)
    def test_empty_and_cross_world(self):
        r=connect(graph(),{"world":"eu","cities":[]});self.assertEqual(r["audit"]["directed_corridors"],0)
        with self.assertRaises(ValueError):connect(graph(),{"world":"na","cities":[]})
    def test_combined_read_only_export(self):
        combined={"version":1,"worlds":[catalogue(),{"world":"na","cities":[]}]}
        self.assertEqual(connect(graph(),combined)["audit"]["directed_corridors"],6)
        with self.assertRaises(ValueError):connect(graph(),{"version":1,"worlds":[catalogue(),catalogue()]})
    def test_shared_anchor_and_outside_extent(self):
        c=catalogue();c["cities"].append({"id":"5","name":"Same","country":"DE","lat":50,"lon":10.01});c["cities"].append({"id":"6","name":"Outside","country":"DE","lat":60,"lon":20})
        r=connect(graph(),c);self.assertEqual(r["audit"]["unresolved_anchors"],2);self.assertEqual(r["audit"]["outside_regional_extent_same_country"],1)
        self.assertFalse(any(x["from_city_id"] in ("1","5") or x["to_city_id"] in ("1","5") for x in r["corridors"]))
if __name__=="__main__":unittest.main()
