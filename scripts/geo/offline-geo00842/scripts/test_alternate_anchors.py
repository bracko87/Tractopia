import unittest
from alternate_anchors import alternate
from test_recover_access import fixture
class AlternateTests(unittest.TestCase):
 def test_exact_seed(self):
  g,c=fixture();p=alternate(g,c,['2'],{'1':[{'node':1,'coordinate':g['junctions']['1']}]});self.assertEqual(p['alternate_anchor_review']['linked_targets'],1);self.assertEqual(len(p['corridors']),2);self.assertTrue(all(not q['city_access_confirmed'] for q in p['corridors']))
 def test_wrong_seed_not_moved(self):
  g,c=fixture();p=alternate(g,c,['2'],{'1':[{'node':1,'coordinate':[0,0]}]});self.assertEqual(p['corridors'],[])
 def test_two_uncovered_can_pair(self):
  g,c=fixture();p=alternate(g,c,['1','2'],{});self.assertEqual(p['alternate_anchor_review']['linked_targets'],2)
 def test_nearest_isolated_node_is_not_selected(self):
  g,c=fixture();g['junctions']['9']=[10.02,50];g['coordinates']['9']=[10.02,50];g['junctions']['2']=[10.021,50];g['coordinates']['2']=[10.021,50]
  p=alternate(g,c,['2'],{'1':[{'node':1,'coordinate':g['junctions']['1']}]});self.assertTrue(p['corridors']);self.assertEqual(next(x for x in p['cities'] if x['city_id']=='2')['candidate_road_node'],2)
 def test_no_outside_radius_or_cross_country(self):
  g,c=fixture();c['worlds'][0]['cities'][1]['lat']=55
  self.assertFalse(alternate(g,c,['2'],{'1':[{'node':1,'coordinate':g['junctions']['1']}]})['corridors'])
  c['worlds'][0]['cities'][1]['country']='FR'
  with self.assertRaises(ValueError):alternate(g,c,['2'],{})

 def test_no_target_anchor_skips_pair_search(self):
  from unittest.mock import patch
  g,c=fixture();c['worlds'][0]['cities'][1]['lat']=55
  with patch('alternate_anchors.pair_candidates',side_effect=AssertionError('unnecessary pair search')):
   p=alternate(g,c,['2'],{'1':[{'node':1,'coordinate':g['junctions']['1']}]})
  self.assertEqual(p['corridors'],[]);self.assertEqual(p['alternate_anchor_review']['attempted_pairs'],0)
