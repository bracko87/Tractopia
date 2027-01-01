import unittest,tempfile,pathlib,hashlib
from multi_access import select_multi,choose
from compact_access import overlay
from prepare_osm import shortest,distance
class MultiAccessTests(unittest.TestCase):
 def test_chain_exact_join_and_cap(self):
  coords={1:[10,50],2:[10.01,50],3:[10.02,50],4:[10.03,50],5:[10.20,50]};ways={21:('tertiary',[2,3]),22:('tertiary',[3,4]),23:('unclassified',[4,5])}
  sel,used,_=choose(coords,ways,{1:coords[1],2:coords[2]},{2},{'t':coords[4],'far':coords[5]})
  self.assertEqual(sel['t']['ways'],[21,22]);self.assertEqual(sel['t']['join'],2);self.assertEqual(sel['t']['anchor'],4);self.assertEqual(used,{21,22});self.assertNotIn('far',sel)
 def test_no_geometric_join(self):
  coords={1:[10,50],2:[10,50],3:[10.01,50]}
  s,_,_=choose(coords,{2:('tertiary',[2,3])},{1:coords[1]},{1},{'t':coords[3]})
  self.assertEqual(s,{})
 def test_osm_scan_restriction_barrier_and_exact_replay(self):
  xml='<osm version="0.6"><node id="1" lat="50" lon="10"/><node id="2" lat="50" lon="10.01"/><node id="3" lat="50" lon="10.02"/><node id="4" lat="50.02" lon="10.02"/><node id="5" lat="50.03" lon="10.02"/><node id="6" lat="50.03" lon="10.01"><tag k="barrier" v="gate"/></node><node id="7" lat="50.03" lon="10.03"/><way id="10"><nd ref="1"/><nd ref="2"/><nd ref="3"/><tag k="highway" v="primary"/></way><way id="20"><nd ref="3"/><nd ref="4"/><tag k="highway" v="tertiary"/></way><way id="21"><nd ref="4"/><nd ref="5"/><tag k="highway" v="unclassified"/></way><way id="22"><nd ref="2"/><nd ref="6"/><tag k="highway" v="tertiary"/></way><way id="23"><nd ref="4"/><nd ref="7"/><tag k="highway" v="tertiary"/></way><relation id="100"><member type="way" ref="20" role="from"/><member type="node" ref="4" role="via"/><member type="way" ref="23" role="to"/><tag k="type" v="restriction"/><tag k="restriction" v="no_right_turn"/></relation></osm>'
  with tempfile.TemporaryDirectory() as d:
   p=pathlib.Path(d)/'fixture.osm';p.write_text(xml);sha=hashlib.sha256(p.read_bytes()).hexdigest()
   coords={'1':[10,50],'2':[10.01,50],'3':[10.02,50]};length=round(distance(coords['1'],coords['2'])+distance(coords['2'],coords['3']))
   g={'source':{'sha256':sha},'junctions':{k:coords[k] for k in ('1','3')},'coordinates':coords,'edges':[{'id':'10:2:1','way':10,'from':1,'to':3,'class':'primary','distance_m':length,'nodes':[1,2,3]},{'id':'10:2:-1','way':10,'from':3,'to':1,'class':'primary','distance_m':length,'nodes':[3,2,1]}],'turn_restrictions':[],'audit':{}}
   targets=[{'id':'t','lon':10.02,'lat':50.03}];seed={'s':[{'node':1,'coordinate':coords['1']}]}
   s=select_multi(p,g,targets,[9,49,11,51],sha,seed);self.assertEqual(s['selected'],{})
   p.write_text(xml[:xml.index('<relation')]+'</osm>');sha=hashlib.sha256(p.read_bytes()).hexdigest();g['source']['sha256']=sha
   s=select_multi(p,g,targets,[9,49,11,51],sha,seed);self.assertEqual(s['selected']['t']['ways'],[20,21]);self.assertNotIn(22,s['ways'])
   out=overlay(g,s);nodes={int(k):v for k,v in out['junctions'].items()}
   self.assertIsNotNone(shortest(nodes,out['edges'],[],1,5));self.assertIsNotNone(shortest(nodes,out['edges'],[],5,1))
