import copy, unittest
from actual_catalogue import normalize, summarize, match_published, verify_pack

def row(id=1,world="eu",country="DE"):
    return {"id":id,"world_id":world,"iso2":country,"source_code":country+".01","name":"City "+str(id),
            "latitude":50,"longitude":10,"geonames_id":id+1000,"wikidata_id":None,"active":False,
            "verified_at":None,"coverage_status":"included"}

def pack(cat):
    cities=[{"city_id":c["id"],"candidate_road_node":int(c["id"])} for c in cat["worlds"][0]["cities"]]
    return {"world":"eu","status":"candidate-only","catalogue_kind":cat["worlds"][0]["kind"],"cities":cities,
            "corridors":[{"from_city_id":"1","to_city_id":"2","status":"candidate-only","road_reviewed":False,"city_access_confirmed":False,"road_anchor_distance_m":1000}]}

class ActualCatalogueTest(unittest.TestCase):
    def test_inactive_cities_preserved_as_candidates(self):
        c,s=normalize([row(),row(2,"na","US")])
        self.assertEqual(s["eu"]["total"],1);self.assertEqual(s["na"]["active"],0)
        self.assertFalse(c["worlds"][0]["cities"][0]["verified"])
        self.assertEqual(c["worlds"][1]["cities"][0]["id"],"2")
    def test_duplicate_and_cross_world_rejected(self):
        for rows in ([row(),row()], [row(1,"na","DE")]):
            with self.assertRaises(ValueError):normalize(rows)
        x=row();x["active"]=True
        with self.assertRaises(ValueError):normalize([x])
    def test_coverage_exclusion(self):
        x=row();x["coverage_status"]="excluded"
        c,s=normalize([x])
        self.assertEqual(c["worlds"][0]["cities"],[]);self.assertEqual(s["eu"]["excluded_or_pending"],1)
    def test_coverage_and_conflicts(self):
        c,s=normalize([row(),row(2),row(3,"na","US")]);p=pack(c)
        r=summarize(c,[p],s)
        self.assertEqual(r["eu"]["cities_with_any_candidate"],2)
        self.assertEqual(r["eu"]["directed_candidate_corridors"],1)
        self.assertEqual(r["na"]["unexamined_cities"],1)
        self.assertEqual(r["eu"]["activated"],0)
        r=summarize(c,[p,p],s)
        self.assertEqual(r["eu"]["directed_candidate_corridors"],0)
        self.assertEqual(r["eu"]["overlap_directions_held"],1)
        p["corridors"][0]["to_city_id"]="3"
        with self.assertRaises(ValueError):summarize(c,[p],s)
    def test_replay_rejects_bad_distance(self):
        graph={"edges":[{"id":"a","from":1,"to":2,"way":10,"distance_m":1000}],"turn_restrictions":[],"coordinates":{"1":[10,50],"2":[10.01,50]}}
        c={"from_road_node":1,"to_road_node":2,"road_anchor_distance_m":1000,"source_edge_ids":["a"],"display_points":[[10,50],[10.01,50]],"selected_facilities":[]}
        p={"corridors":[c]}
        self.assertEqual(verify_pack(graph,p),1)
        c["road_anchor_distance_m"]=999
        with self.assertRaises(ValueError):verify_pack(graph,p)
    def test_published_scope_never_approved(self):
        c,s=normalize([row(),row(2)])
        anchors=[{"world":"eu","country":"DE","region":"DE.01","geonames_id":1000+i,"lat":50,"lon":10} for i in [1,2]]
        link={"world":"eu","from_geonames_id":1001,"to_geonames_id":1002,"published_distance":10,"published_unit":"km","scope":"highway extent","source_record_ref":"ref","evidence_url":"https://example.invalid"}
        data=[{"groups":[{"cities":anchors,"corridors":[link],"source":{}}]}]
        out=match_published(c,data)
        self.assertEqual(out[0]["status"],"identity-matched-scope-held")
        anchors[1]["lat"]=51
        self.assertEqual(match_published(c,data),[])
if __name__=="__main__":unittest.main()
