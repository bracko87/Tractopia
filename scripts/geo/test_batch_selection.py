import unittest
from batch_selection import select_batches,MiB
from seam_plan import choose_seams
def city(id,country,lon=0):
    return {"id":id,"country":country,"lon":lon,"lat":50}
class PlannedBatchTest(unittest.TestCase):
    def test_budget_and_world_balance(self):
        cat={"worlds":[{"world":"eu","cities":[city("1","DE"),city("2","DE")]},{"world":"na","cities":[city("3","US")]}]}
        plan={"sources":[{"world":"eu","source_id":"de","source_url":"https://download.geofabrik.de/europe/de-latest.osm.pbf","city_ids":["1","2"],"source_previously_prepared":False},{"world":"na","source_id":"us/ohio","source_url":"https://download.geofabrik.de/north-america/us/ohio-latest.osm.pbf","city_ids":["3"],"source_previously_prepared":False}]}
        sizes=[[g["world"],g["source_id"],str(len(g["city_ids"])),str(50*MiB),g["source_url"]] for g in plan["sources"]]
        d=select_batches(cat,plan,sizes,100*MiB,2)
        self.assertEqual(d["target_cities"],3);self.assertEqual(d["selected_bytes"],100*MiB)
        self.assertEqual([x["world"] for x in d["selected"]],["eu","na"])
        self.assertEqual(d["selected"][1]["region"],"Ohio")
        d=select_batches(cat,plan,sizes,50*MiB,2)
        self.assertEqual(len(d["selected"]),1)
        self.assertEqual(select_batches(cat,plan,sizes,100*MiB,2,max_source_bytes=40*MiB)["selected"],[])
        with self.assertRaises(ValueError):select_batches(cat,plan,sizes,max_source_bytes=769*MiB)
        sizes[0][3]=str(900*MiB)
        d=select_batches(cat,plan,sizes,1000*MiB,2)
        self.assertEqual([x["world"] for x in d["selected"]],["na"])
        self.assertEqual(d["held"][0]["reason"],"unknown-or-oversized-source")
    def test_exact_junction_seam_selection(self):
        new={"new":("eu",{1,2,3,4})}
        prior={"same":("eu",{2,3}),"other":("na",{1,2,3,4}),"none":("eu",{9}),"weak":("eu",{4})}
        self.assertEqual(choose_seams(new,prior,1),[{"pair":["new","same"],"shared_junction_ids":2,"status":"seam-review-only"}])
if __name__=="__main__":unittest.main()
