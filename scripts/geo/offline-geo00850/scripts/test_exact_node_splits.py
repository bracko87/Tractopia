import unittest
from exact_node_splits import split,choose_splits
from prepare_osm import segment_distance
class ShapeNodeTest(unittest.TestCase):
 def graph(self):
  c={1:[0,0],2:[.001,0],3:[.002,0]}
  n={str(i):c[i] for i in [1,3]}
  l=round(segment_distance([1,2,3],c))
  return {'coordinates':{str(i):v for i,v in c.items()},'junctions':n,'edges':[{'id':'one','way':1,'class':'primary','from':1,'to':3,'nodes':[1,2,3],'distance_m':l},{'id':'back','way':1,'class':'primary','from':3,'to':1,'nodes':[3,2,1],'distance_m':l}],'audit':{},'turn_restrictions':[]}
 def test_shape_split(self):
  g=self.graph();n=split(g,{'a':[2]});self.assertEqual(len(n['edges']),4);self.assertEqual(n['junctions']['2'],[.001,0]);self.assertEqual({e['way'] for e in n['edges']},{1});self.assertEqual(g['edges'][0]['nodes'],[1,2,3])
 def test_offroad_rejected(self):
  with self.assertRaises(ValueError):split(self.graph(),{'a':[99]})
 def test_nearest_exact(self):
  self.assertEqual(choose_splits(self.graph(),[{'id':'a','lon':.001,'lat':0}],{}),{'a':[2]})
