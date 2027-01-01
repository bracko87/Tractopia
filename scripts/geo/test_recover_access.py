import unittest
from test_connect_catalogue import graph,catalogue
from recover_access import recover, bounded_route, Spatial
from prepare_osm import search_index
from select_access_ways import score_way, connected_road_vertices

def fixture(directions=(1,-1)):
    g=graph(directions);c=catalogue()
    for i in c['cities']:i['region']='Fixture'
    c['kind']='test'
    return g,{'worlds':[c]}

class RecoveryTests(unittest.TestCase):
    def test_exact_existing_anchor_and_both_directions(self):
        g,c=fixture();p=recover(g,c,['2'],{'1':[{'node':1,'coordinate':g['junctions']['1']}]})
        self.assertEqual(p['access_recovery']['newly_linked_targets'],1)
        self.assertEqual(len(p['corridors']),2)
        self.assertTrue(all(not r['city_access_confirmed'] for r in p['corridors']))
    def test_mismatched_anchor_held(self):
        g,c=fixture();p=recover(g,c,['2'],{'1':[{'node':1,'coordinate':[0,0]}]})
        self.assertEqual(p['corridors'],[])
    def test_turn_restriction_and_length_limit(self):
        g,c=fixture((1,));g['turn_restrictions']=[(1,2,2,'no_straight_on')]
        self.assertIsNone(bounded_route({int(k):v for k,v in g['junctions'].items()},search_index(g['edges'],g['turn_restrictions']),1,3))
        self.assertIsNone(bounded_route({int(k):v for k,v in g['junctions'].items()},search_index(g['edges'],[]),1,3,1500))
    def test_required_way_replayed(self):
        g,c=fixture();covered={'1':[{'node':1,'coordinate':g['junctions']['1']}]}
        p=recover(g,c,['2'],covered,{'2':1});self.assertEqual(len(p['corridors']),2);self.assertTrue(all('1-2' in v['source_edge_ids'] or '2-1' in v['source_edge_ids'] for v in p['corridors']))
        p=recover(g,c,['2'],covered,{'2':99});self.assertEqual(p['corridors'],[])
    def test_no_shared_anchor(self):
        g,c=fixture();g['junctions']={'1':g['junctions']['1']};g['edges']=[]
        p=recover(g,c,['2'],{'1':[{'node':1,'coordinate':g['junctions']['1']}]});self.assertEqual(p['corridors'],[])
    def test_connector_score_real_shared_node(self):
        base={1:[10,50]}
        self.assertIsNotNone(score_way([(1,[10,50]),(2,[10.01,50])],base,[10.01,50]))
        self.assertIsNone(score_way([(1,[10,50]),(2,[10.01,50])],base,[10.01,50],set()))
        g,_=fixture();self.assertEqual(connected_road_vertices(g,{'1':[{'node':1,'coordinate':g['junctions']['1']}]}),{1,2,3,4})
        self.assertEqual(connected_road_vertices(g,{'1':[{'node':1,'coordinate':[0,0]}]}),set())
        self.assertIsNone(score_way([(4,[10,50]),(2,[10.01,50])],base,[10.01,50]))
        self.assertIsNone(score_way([(1,[10.001,50]),(2,[10.01,50])],base,[10.01,50]))
        self.assertIsNone(score_way([(1,[10,50]),(2,[10.2,50])],base,[10.2,50]))
        self.assertIsNone(score_way([(1,[10,50]),(2,[10.01,50])],base,[11,50]))

if __name__=='__main__':unittest.main()
