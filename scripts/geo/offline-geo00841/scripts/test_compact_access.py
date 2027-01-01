import unittest,tempfile,pathlib,hashlib
from compact_access import select_light,overlay
from select_access_ways import select
from prepare_osm import distance,shortest
class CompactAccessTests(unittest.TestCase):
 def test_light_selection_parity_and_overlay_split(self):
  xml='<osm version="0.6"><node id="1" lat="50" lon="10"/><node id="2" lat="50" lon="10.01"/><node id="3" lat="50" lon="10.02"/><node id="4" lat="50.01" lon="10.01"/><node id="5" lat="50.011" lon="10.01"><tag k="barrier" v="gate"/></node><way id="10"><nd ref="1"/><nd ref="2"/><nd ref="3"/><tag k="highway" v="primary"/></way><way id="20"><nd ref="2"/><nd ref="4"/><tag k="highway" v="tertiary"/></way><way id="21"><nd ref="2"/><nd ref="5"/><tag k="highway" v="tertiary"/></way></osm>'
  with tempfile.TemporaryDirectory() as d:
   p=pathlib.Path(d)/'fixture.osm';p.write_text(xml);sha=hashlib.sha256(p.read_bytes()).hexdigest()
   coords={'1':[10,50],'2':[10.01,50],'3':[10.02,50]}
   g={'source':{'sha256':sha},'junctions':{k:coords[k] for k in ('1','3')},'coordinates':coords,'edges':[{'id':'10:2:1','way':10,'from':1,'to':3,'class':'primary','distance_m':round(distance(coords['1'],coords['2'])+distance(coords['2'],coords['3'])),'nodes':[1,2,3]},{'id':'10:2:-1','way':10,'from':3,'to':1,'class':'primary','distance_m':round(distance(coords['1'],coords['2'])+distance(coords['2'],coords['3'])),'nodes':[3,2,1]}],'turn_restrictions':[],'audit':{}}
   targets=[{'id':'t','lon':10.01,'lat':50.01}];seed={'s':[{'node':1,'coordinate':coords['1']}]}
   a=select(p,g,targets,[9,49,11,51],sha,seed);b=select_light(p,g,targets,[9,49,11,51],sha,seed)
   self.assertEqual(a['selected'],b['selected']);self.assertEqual(b['selected']['t']['way'],20)
   out=overlay(g,b);self.assertEqual(len(g['edges']),2);self.assertEqual(len(out['edges']),6)
   self.assertIsNotNone(shortest({int(k):v for k,v in out['junctions'].items()},out['edges'],[],1,4))
   self.assertIsNotNone(shortest({int(k):v for k,v in out['junctions'].items()},out['edges'],[],4,1))
 def test_mismatched_join_rejected(self):
  g={'source':{'sha256':'a'},'coordinates':{'1':[0,0]}}
  with self.assertRaises(ValueError):overlay(g,{'source_sha256':'a','coordinates':{1:[1,1]}})
 def test_no_candidate_ways_no_second_scan(self):
  from unittest.mock import patch
  import osmium
  xml='<osm version="0.6"><node id="1" lat="50" lon="10"/><node id="2" lat="50" lon="10.01"/><way id="10"><nd ref="1"/><nd ref="2"/><tag k="highway" v="primary"/></way></osm>'
  with tempfile.TemporaryDirectory() as d:
   p=pathlib.Path(d)/'fixture.osm';p.write_text(xml);sha=hashlib.sha256(p.read_bytes()).hexdigest();coords={'1':[10,50],'2':[10.01,50]};g={'source':{'sha256':sha},'junctions':coords,'coordinates':coords,'edges':[{'id':'10:1:1','way':10,'from':1,'to':2,'class':'primary','distance_m':715,'nodes':[1,2]}],'turn_restrictions':[],'audit':{}}
   original=osmium.SimpleHandler.apply_file;calls=[]
   def count(self,*a,**k):calls.append(1);return original(self,*a,**k)
   with patch.object(osmium.SimpleHandler,'apply_file',count):q=select_light(p,g,[{'id':'t','lon':10.01,'lat':50}], [9,49,11,51],sha,{'s':[{'node':1,'coordinate':coords['1']}]})
   self.assertEqual(len(calls),1);self.assertEqual(q['selected_way_count'],0);self.assertEqual(q['reference_count'],0)
