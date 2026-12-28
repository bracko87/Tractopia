import pathlib, hashlib, zipfile, json, unicodedata
archive=pathlib.Path.home()/"Tractopia-GeoArchive"
digest="9c3148d706e2d65b255df552b3a7e8124ffa5bd98b779a4f6c0f9ad96178a7fa"
file=archive/(digest+"-cities500.zip")
with file.open("rb") as f:
    if hashlib.file_digest(f,"sha256").hexdigest()!=digest: raise SystemExit("Archive checksum mismatch")
def norm(s):
    return "".join(c for c in unicodedata.normalize("NFKD",s.casefold()) if not unicodedata.combining(c))
items=[]
with zipfile.ZipFile(file) as z, z.open("cities500.txt") as f:
    for line in f:
        r=line.decode("utf-8").rstrip("\r\n").split("\t")
        if len(r)!=19 or r[8]!="RS" or r[6]!="P": continue
        if not any(norm(n)=="aleksandrovo" for n in [r[1],r[2],*r[3].split(",")]): continue
        items.append(dict(zip(["geonames_id","name","ascii_name","alternate_names","latitude","longitude","feature_class","feature_code","country","alternate_country","admin1","admin2","admin3","admin4","population","elevation","dem","timezone","modified"],r)))
print(json.dumps({"sha256":digest,"candidates":items,"count":len(items)},ensure_ascii=True,indent=2))
if not items: print("No match in cities500; full Serbian GeoNames extract required.")
