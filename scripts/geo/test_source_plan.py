import unittest
from source_plan import in_ring,extract_index,choose
def feature(id,parent,ring,holes=None):
    return {"properties":{"id":id,"parent":parent,"urls":{"pbf":"https://download.geofabrik.de/"+id+"-latest.osm.pbf"}},"geometry":{"type":"Polygon","coordinates":[ring]+(holes or [])}}
class SourcePlanTest(unittest.TestCase):
    def test_smallest_real_extract_and_holes(self):
        big=[[0,0],[10,0],[10,10],[0,10],[0,0]];small=[[1,1],[5,1],[5,5],[1,5],[1,1]];hole=[[2,2],[3,2],[3,3],[2,3],[2,2]]
        idx=extract_index({"features":[feature("europe",None,big),feature("big","europe",big),feature("small","big",small,[hole]),feature("north-america",None,big),feature("other","north-america",small)]})
        self.assertEqual(choose(1.5,1.5,idx["eu"])[0],"small")
        self.assertEqual(choose(2.5,2.5,idx["eu"])[0],"big")
        self.assertEqual(choose(1.5,1.5,idx["na"])[0],"other")
        self.assertIsNone(choose(12,12,idx["eu"]))
        self.assertTrue(in_ring(0,5,big))
if __name__=="__main__":unittest.main()
