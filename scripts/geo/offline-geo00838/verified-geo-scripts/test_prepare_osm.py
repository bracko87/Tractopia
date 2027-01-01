import json, tempfile, unittest, pathlib
from rehearse_route import route_facilities
from prepare_osm import directions, facility, nearest_nodes, compact, shortest, audit, read_extract, distance, region_allowed

class PreparationTest(unittest.TestCase):
    def test_world_and_partial_country_scope(self):
        self.assertTrue(region_allowed("na","US","Rhode-Island"))
        self.assertTrue(region_allowed("na","CA","Prince-Edward-Island"))
        self.assertTrue(region_allowed("na","MX","Nuevo-León"))
        self.assertFalse(region_allowed("na","US","Hawaii"))
        self.assertFalse(region_allowed("na","MX","Oaxaca"))
        self.assertFalse(region_allowed("eu","US","Rhode-Island"))
    def test_hgv_access_conditional_and_oneway(self):
        self.assertEqual(directions({"highway":"motorway"})[0],(1,))
        self.assertEqual(directions({"highway":"primary","oneway":"-1"})[0],(-1,))
        self.assertEqual(directions({"highway":"primary","access":"private","hgv":"yes"})[0],(1,-1))
        self.assertEqual(directions({"highway":"primary","hgv:backward":"no"})[0],(1,))
        for tags in [{"hgv":"no"},{"access":"delivery"},{"maxweight":"7.5"},{"oneway:conditional":"no @ (Mo)"},
                     {"maxheight:physical":"3.5"},{"oneway":"reversible"},{"area":"yes"},{"construction":"primary"}]:
            self.assertFalse(directions({"highway":"primary",**tags})[0])
    def test_compaction_preserves_source_length_and_direction(self):
        coords={1:[0,0],2:[.01,.01],3:[.02,0],4:[.03,0],5:[.01,.01],6:[.01,-.01]}
        ways={10:("primary",(1,),[1,2,3,4]),20:("primary",(1,-1),[5,6])}
        nodes,edges=compact(ways,coords)
        self.assertEqual(len(nodes),4)
        self.assertEqual(len(edges),3)
        path=shortest(nodes,edges,[],1,4)
        self.assertEqual(path["distance_m"],round(sum(distance(coords[a],coords[b]) for a,b in [(1,2),(2,3),(3,4)])))
        self.assertGreater(path["distance_m"],distance(coords[1],coords[4]))
        self.assertIsNone(shortest(nodes,edges,[],4,1))
        self.assertIsNone(shortest(nodes,edges,[],1,6)) # coincident coordinates different OSM IDs
        self.assertEqual(audit(nodes,edges)["weak_components"],2)
    def test_turn_restrictions_and_parallel_ways(self):
        coords={1:[0,0],2:[.01,0],3:[.02,0],4:[.01,.01]}
        ways={10:("primary",(1,),[1,2]),20:("primary",(1,),[2,3]),30:("primary",(1,),[2,4]),40:("primary",(1,),[4,3])}
        turn=[(10,2,20,"no_straight_on")]
        n,e=compact(ways,coords,turns=turn)
        self.assertEqual(shortest(n,e,turn,1,3)["edge_ids"],["10:1:1","30:1:1","40:1:1"])
        self.assertIsNone(shortest(n,e,[(10,2,20,"only_straight_on"),(10,2,20,"no_straight_on")],1,3))
        ways[50]=("primary",(1,),[2,3])
        n,e=compact(ways,coords)
        self.assertEqual(len([x for x in e if x["from"]==2 and x["to"]==3]),2)
    def test_facilities_never_auto_approved_and_geographic_candidates(self):
        f=facility("n15",{"amenity":"parking","hgv":"yes","overnight":"yes"},[0,0])
        self.assertEqual(f["kind"],"truck-parking");self.assertFalse(f["overnight_confirmed"]);self.assertFalse(f["direction_confirmed"])
        self.assertIsNone(facility("n16",{"amenity":"parking"}))
        items=nearest_nodes([f,{"name":"Far","coordinate":[4,4]}],{1:[.001,0]})
        self.assertEqual(items[0]["candidate_road_node"],1)
        self.assertFalse(items[0]["access_verified"])
        self.assertIsNone(items[1]["candidate_road_node"])
    def test_real_parser_on_tiny_synthetic_xml(self):
        xml='''<osm version="0.6" generator="test"><node id="1" lat="50" lon="10"/><node id="2" lat="50" lon="10.01"><tag k="highway" v="rest_area"/></node><node id="3" lat="50" lon="10.02"/><node id="4" lat="50.01" lon="10.01"><tag k="barrier" v="gate"/></node><node id="5" lat="50.02" lon="10.01"/><way id="10"><nd ref="1"/><nd ref="2"/><nd ref="3"/><tag k="highway" v="primary"/></way><way id="20"><nd ref="2"/><nd ref="4"/><tag k="highway" v="primary"/></way><way id="30"><nd ref="2"/><nd ref="5"/><tag k="highway" v="secondary"/></way></osm>'''
        with tempfile.TemporaryDirectory() as d:
            p=pathlib.Path(d)/"fixture.osm";p.write_text(xml)
            a=read_extract(p,set());b=read_extract(p,{30});c=read_extract(p,set(),major_secondary=True);bounded=read_extract(p,set(),major_secondary=True,bounds=(9.99,49.99,10.03,50.005))
        self.assertEqual(set(a.ways),{10});self.assertEqual(set(b.ways),{10,30});self.assertEqual(set(c.ways),{10,30});self.assertEqual(set(bounded.ways),{10})
        self.assertEqual(a.holds["barrier-or-restricted-node"],1)
        self.assertEqual(a.facilities[0]["kind"],"rest-area")
    def test_road_ref_only_index_exact_parity(self):
        xml='<osm version="0.6"><node id="1" lat="50" lon="10"/><node id="2" lat="50.1" lon="10.1"/><node id="3" lat="50.2" lon="10.2"><tag k="amenity" v="fuel"/></node><node id="4" lat="50.3" lon="10.3"><tag k="barrier" v="gate"/></node><way id="10"><nd ref="1"/><nd ref="2"/><tag k="highway" v="primary"/></way><way id="11"><nd ref="2"/><nd ref="4"/><tag k="highway" v="primary"/></way><way id="12"><nd ref="2"/><nd ref="5"/><tag k="highway" v="primary"/></way></osm>'
        with tempfile.TemporaryDirectory() as d:
            p=pathlib.Path(d)/'fixture.osm';p.write_text(xml)
            a=read_extract(p,set());b=read_extract(p,set(),road_ref_index=True);c=read_extract(p,set(),road_ref_index=True,road_ref_feature_filter=True)
            for k in ('ways','coords','facilities','places','blocked_nodes','turns','held_ways','holds','refs'):
                self.assertEqual(getattr(a,k),getattr(b,k),k)
                self.assertEqual(getattr(a,k),getattr(c,k),k)
    def test_route_stop_offsets_are_candidates_only(self):
        edges=[{"id":"a","from":1,"to":2,"distance_m":1200},{"id":"b","from":2,"to":3,"distance_m":800}]
        route={"from_road_node":1,"edge_ids":["a","b"]}
        f=[{"osm_ref":"n2","name":"Rest","kind":"rest-area","candidate_road_node":2,"exact_road_node":2,"candidate_distance_m":0,"overnight_confirmed":True},
           {"osm_ref":"n9","name":"Other","kind":"fuel-station","candidate_road_node":9}]
        out=route_facilities(route,edges,f);self.assertEqual(len(out),1);self.assertEqual(out[0]["road_anchor_offset_m"],1200);self.assertFalse(out[0]["overnight_confirmed"]);self.assertFalse(out[0]["direction_confirmed"])
    def test_sparse_20000_vertex_chain(self):
        coords={i:[i*.00001,0] for i in range(1,20001)}
        n,e=compact({1:("primary",(1,-1),list(coords))},coords)
        self.assertEqual(len(n),2);self.assertEqual(len(e),2)
        self.assertEqual(len(e[0]["nodes"]),20000);self.assertIsNotNone(shortest(n,e,[],1,20000))

if __name__=="__main__":unittest.main()
