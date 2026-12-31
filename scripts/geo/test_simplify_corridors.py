import unittest
from simplify_corridors import stops_for_corridor,simplify,build_pack
def f(i,offset,kind="rest-area",distance=10):
    return {"osm_ref":str(i),"kind":kind,"road_anchor_offset_m":offset,"facility_to_anchor_m":distance,"exact_road_node":False,"overnight_confirmed":True}
class SimplificationTests(unittest.TestCase):
    def test_180km_at_most_four_and_rest_first(self):
        many=[f(i,i*1000) for i in range(1,180)]+[f(900,90000,"fuel-station",0)]
        result=stops_for_corridor(many,180000)
        self.assertEqual(len(result),4)
        self.assertTrue(all(x["kind"]=="rest-area" and not x["overnight_confirmed"] for x in result))
        self.assertTrue(all(b["road_anchor_offset_m"]-a["road_anchor_offset_m"]>=20000 for a,b in zip(result,result[1:])))
    def test_fuel_fallback_only_and_no_short_trip_fuel(self):
        fuel=[f(i,i*10000,"fuel-station") for i in range(1,10)]
        self.assertEqual(len(stops_for_corridor(fuel,100000)),2)
        self.assertEqual(stops_for_corridor(fuel,20000),[])
        self.assertEqual(stops_for_corridor([f(1,50000,"rest-area",2000)],100000),[])
    def test_simplifies_display_retains_endpoints(self):
        points=[[i*.001,0] for i in range(1000)]
        self.assertEqual(simplify(points),[points[0],points[-1]])
    def test_pack_retains_only_selected_direction_and_source_distance(self):
        d={"version":1,"status":"candidate-only","world":"eu","region":"Test","source":{"sha256":"test"},"junctions":{"1":[0,0],"2":[.01,0],"3":[.02,0]},"coordinates":{"1":[0,0],"2":[.01,0],"3":[.02,0]},"edges":[{"id":"a","way":1,"from":1,"to":2,"distance_m":1500,"nodes":[1,2]},{"id":"b","way":2,"from":2,"to":3,"distance_m":1500,"nodes":[2,3]}],"turn_restrictions":[],"place_candidates":[{"name":"A","osm_ref":"n1","candidate_road_node":1,"candidate_distance_m":0},{"name":"B","osm_ref":"n3","candidate_road_node":3,"candidate_distance_m":0}],"facility_candidates":[]}
        out=build_pack(d,[["A","B"],["B","A"]])
        self.assertEqual(out["audit"]["retained_corridors"],1);self.assertEqual(out["audit"]["held"],1)
        self.assertEqual(out["corridors"][0]["distance_m"],3000);self.assertEqual(len(out["corridors"][0]["display_points"]),2)
        self.assertFalse(out["corridors"][0]["road_reviewed"])
        with self.assertRaises(ValueError):build_pack(d,[["A","B"],["A","B"]])
if __name__=="__main__":unittest.main()
