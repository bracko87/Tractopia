import unittest
from vehicle_access_pilot import axle_limit,eligible,policy,mark_profile_pack
from connect_catalogue import connect
from actual_catalogue import summarize
from prepare_osm import directions

class VehiclePilotTests(unittest.TestCase):
    def test_numeric_only(self):
        for v in ('8','10','11.5','8.250'):self.assertIsNotNone(axle_limit(v))
        for v in (None,8,'','0','-1','NaN','inf','11.5 t','8;10','8 @ wet','8,5','101',' 8','1e1'):
            self.assertIsNone(axle_limit(v),v)
    def test_profile_threshold(self):
        self.assertTrue(eligible('8','8'))
        self.assertTrue(eligible('8','11.5'))
        self.assertFalse(eligible('11.5','10'))
        self.assertFalse(eligible(None,'11.5'))
    def test_default_policy_unchanged(self):
        t={'highway':'primary','maxaxleload':'11.5'}
        self.assertEqual(directions(t),((),'conditional-or-vehicle-limit'))
        evidence={};self.assertEqual(policy('11.5',evidence)(42,t),((1,-1),None))
        self.assertEqual(evidence,{42:{'maxaxleload':'11.5','directions':[1,-1]}})
        self.assertEqual(directions(t),((),'conditional-or-vehicle-limit'))
    def test_other_limits_never_relaxed(self):
        for key in ('maxweight','maxheight','maxwidth','maxlength','hazmat','maxaxleload:forward','maxaxleload:conditional','maxweightrating','access:conditional','oneway:hgv:conditional','surface:conditional'):
            evidence={};t={'highway':'primary','maxaxleload':'11.5',key:'no'}
            self.assertFalse(policy('8',evidence)(42,t)[0],key);self.assertEqual(evidence,{})
    def test_access_and_operational_checks(self):
        for tag in ({'hgv':'no'},{'access':'private'},{'hgv':'destination'},{'oneway':'unknown'},{'construction':'yes'},{'area':'yes'}):
            evidence={};self.assertFalse(policy('8',evidence)(42,{'highway':'primary','maxaxleload':'11.5',**tag})[0]);self.assertEqual(evidence,{})
    def test_direction_preserved(self):
        for tags,expected in [({'oneway':'-1'},(-1,)),({'oneway':'yes'},(1,)),({'hgv:backward':'no'},(1,))]:
            self.assertEqual(policy('8',{})(42,{'highway':'primary','maxaxleload':'8',**tags})[0],expected)
    def test_unknown_profile_rejected(self):
        with self.assertRaises(ValueError):policy(None,{})
    def test_plain_roads_unchanged(self):
        for tags in ({'highway':'motorway'},{'highway':'primary','hgv':'no'},{'highway':'primary','oneway':'-1'},{'highway':'primary','maxweight':'3.5'}):
            evidence={};self.assertEqual(policy('8',evidence)(42,tags),directions(tags));self.assertFalse(evidence)

    def test_profile_pack_cannot_enter_general_network(self):
        graph={"version":1,"status":"profile-candidate-only","world":"eu","edges":[{"id":"42:1:1","way":42}]}
        p={"world":"eu","corridors":[{"source_edge_ids":["42:1:1"]}]}
        mark_profile_pack(graph,p,"8",{42:{"maxaxleload":"10","directions":[1]}})
        self.assertEqual(p["corridors"][0]["pilot_min_limit_t"],"10")
        self.assertFalse(p["general_network_eligible"])
        with self.assertRaises(ValueError):connect(graph,{})
        with self.assertRaises(ValueError):summarize({"worlds":[{"world":"eu","cities":[],"kind":"test"}]},[p],{})
    def test_replay_rejects_bad_profile_or_direction(self):
        graph={"edges":[{"id":"42:1:1","way":42}]}
        for profile,proof in (("11.5",{"maxaxleload":"10","directions":[1]}),("8",{"maxaxleload":"10","directions":[-1]})):
            with self.assertRaises(ValueError):mark_profile_pack(graph,{"corridors":[{"source_edge_ids":["42:1:1"]}]},profile,{42:proof})

if __name__=='__main__':unittest.main()
