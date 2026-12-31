-- Generated local-only atomic installer. Do not edit; use generator.
BEGIN;
-- 0050_truck_foundation
DO $$ BEGIN
 IF current_database()<>'tractopia_dev' OR (inet_server_addr() IS NOT NULL AND inet_server_addr() NOT IN ('127.0.0.1'::inet,'::1'::inet)) THEN RAISE EXCEPTION 'Local Tractopia database required'; END IF;
 IF NOT EXISTS(SELECT 1 FROM tractopia.schema_migrations WHERE version='0049_trailer_cargo_review') OR (SELECT count(*) FROM tractopia.trailer_models)<>300 OR (SELECT count(*) FROM tractopia.cargo_items)<>3110 OR (SELECT count(*) FROM tractopia.cargo_item_transport_forms)<>7480 THEN RAISE EXCEPTION 'Complete CAR-006.5 first'; END IF;
END $$;
CREATE TABLE tractopia.truck_families (
 code text PRIMARY KEY CHECK(code ~ '^[a-z][a-z0-9-]*$'),
 world_id text NOT NULL REFERENCES tractopia.worlds(id),
 manufacturer text NOT NULL CHECK(btrim(manufacturer)<>''),
 model_name text NOT NULL CHECK(btrim(model_name)<>''),
 production_status text NOT NULL CHECK(production_status IN ('current','used-only')),
 available_from_year integer NOT NULL CHECK(available_from_year BETWEEN 2000 AND 2026),
 verified_on date NOT NULL DEFAULT DATE '2026-12-31',
 market_source text NOT NULL CHECK(market_source LIKE 'https://%'),
 year_status_source text NOT NULL CHECK(year_status_source LIKE 'https://%'),
 UNIQUE(world_id,manufacturer,model_name), UNIQUE(code,world_id)
);
CREATE TABLE tractopia.truck_models (
 code text PRIMARY KEY CHECK(code ~ '^[a-z][a-z0-9-]*$'),
 family_code text NOT NULL,
 world_id text NOT NULL,
 truck_class text NOT NULL CHECK(truck_class IN ('light-rigid','medium-rigid','heavy-rigid','standard-tractor','long-distance-tractor','heavy-duty-tractor')),
 body_type text NOT NULL CHECK(body_type IN ('dry-box','refrigerated','industrial-flatbed','construction-tipper','recycling-body','none')),
 payload_t integer NOT NULL CHECK(payload_t BETWEEN 3 AND 80),
 capacity integer CHECK(capacity>0),
 trailer_payload_t integer CHECK(trailer_payload_t BETWEEN 3 AND 80),
 coupling text NOT NULL CHECK(coupling IN ('none','semi','drawbar')),
 reference_price integer NOT NULL CHECK(reference_price>0),
 durability integer NOT NULL CHECK(durability BETWEEN 1 AND 100),
 maintenance_factor numeric(4,2) NOT NULL CHECK(maintenance_factor>0),
 FOREIGN KEY(family_code,world_id) REFERENCES tractopia.truck_families(code,world_id),
 UNIQUE(code,world_id),
 CHECK(CASE truck_class WHEN 'light-rigid' THEN payload_t BETWEEN 3 AND 4
 WHEN 'medium-rigid' THEN payload_t BETWEEN 5 AND 8
 WHEN 'heavy-rigid' THEN payload_t BETWEEN 9 AND 15
 WHEN 'standard-tractor' THEN payload_t BETWEEN 20 AND 28
 WHEN 'long-distance-tractor' THEN payload_t BETWEEN 20 AND 30
 ELSE payload_t BETWEEN 30 AND 80 END),
 CHECK((truck_class LIKE '%-tractor' AND body_type='none' AND capacity IS NULL AND coupling='semi' AND trailer_payload_t=payload_t)
 OR (truck_class LIKE '%-rigid' AND body_type<>'none' AND capacity IS NOT NULL AND
 ((coupling='none' AND trailer_payload_t IS NULL) OR (truck_class='heavy-rigid' AND coupling='drawbar' AND trailer_payload_t IS NOT NULL))))
);
CREATE INDEX truck_models_market_idx ON tractopia.truck_models(world_id,truck_class,family_code);
CREATE TABLE tractopia.company_trucks (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 company_id bigint NOT NULL, world_id text NOT NULL, model_code text NOT NULL,
 condition_pct numeric(5,2) NOT NULL DEFAULT 100 CHECK(condition_pct BETWEEN 0 AND 100),
 distance_km bigint NOT NULL DEFAULT 0 CHECK(distance_km>=0),
 purchased_at timestamptz NOT NULL DEFAULT now(),
 FOREIGN KEY(company_id,world_id) REFERENCES tractopia.companies(id,world_id),
 FOREIGN KEY(model_code,world_id) REFERENCES tractopia.truck_models(code,world_id)
);
CREATE INDEX company_trucks_company_idx ON tractopia.company_trucks(company_id);
CREATE TABLE tractopia.truck_body_cargo_compatibility (
 body_type text NOT NULL CHECK(body_type IN ('dry-box','refrigerated','industrial-flatbed','construction-tipper','recycling-body')),
 subcategory_code text NOT NULL REFERENCES tractopia.cargo_subcategories(code),
 transport_form_code text NOT NULL REFERENCES tractopia.cargo_transport_forms(code),
 PRIMARY KEY(body_type,subcategory_code,transport_form_code)
);
GRANT SELECT ON tractopia.truck_families,tractopia.truck_models TO tractopia_local_api;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0050_truck_foundation');

-- 0051_truck_catalogue
INSERT INTO tractopia.truck_families(code,world_id,manufacturer,model_name,production_status,available_from_year,market_source,year_status_source) VALUES
('eu-mercedes-benz-atego','eu','Mercedes-Benz','Atego','current',2000,'https://www.mercedes-benz-trucks.com/gb/en/trucks/atego-distribution.html','https://www.mercedes-benz-trucks-retail.pl/content/dam/retail/global/Mercedes-Benz-Truck-Retrofitting-en.pdf.coredownload.pdf'),
('eu-mercedes-benz-actros','eu','Mercedes-Benz','Actros','current',2000,'https://www.mercedes-benz-trucks.com/gb/en/trucks.html','https://www.mercedes-benz-trucks-retail.pl/content/dam/retail/global/Mercedes-Benz-Truck-Retrofitting-en.pdf.coredownload.pdf'),
('eu-mercedes-benz-arocs','eu','Mercedes-Benz','Arocs','current',2022,'https://www.mercedes-benz-trucks.com/gb/en/trucks.html','https://special.mercedes-benz-trucks.com/fileadmin/user_upload/Documents/Defence/DT_defence_br_2022_screen.pdf'),
('eu-mercedes-benz-axor','eu','Mercedes-Benz','Axor','used-only',2001,'https://www.tso-int.com/DE/de/axor.html','https://www.tuev-verband.de/fileadmin/user_upload/Content_local/2019_TUEV-Verband_Nutzfahrzeug-Report.pdf'),
('eu-man-tgl','eu','MAN','TGL','current',2005,'https://www.man.eu/de/de/lkw/lkw-fuer-branchen/baufahrzeuge-und-betonmischer/baumaschinen-und-betonmischer.html','https://public.man.eu/media/service/asp/media/pl/74231.pdf'),
('eu-man-tgm','eu','MAN','TGM','current',2005,'https://www.man.eu/de/de/lkw/lkw-fuer-branchen/baufahrzeuge-und-betonmischer/baumaschinen-und-betonmischer.html','https://public.man.eu/media/service/asp/media/pl/74231.pdf'),
('eu-man-tgs','eu','MAN','TGS','current',2008,'https://www.man.eu/de/de/lkw/lkw-fuer-branchen/baufahrzeuge-und-betonmischer/baumaschinen-und-betonmischer.html','https://public.man.eu/media/service/asp/media/pl/74231.pdf'),
('eu-man-tgx','eu','MAN','TGX','current',2008,'https://www.man.eu/de/de/lkw/lkw-fuer-branchen/baufahrzeuge-und-betonmischer/baumaschinen-und-betonmischer.html','https://public.man.eu/media/service/asp/media/pl/74231.pdf'),
('eu-daf-xb','eu','DAF','XB','current',2023,'https://www.daf.com/en/products-and-services/daf-model-range','https://www.daf.com/en/about-daf/daf-history/timeline'),
('eu-daf-xd','eu','DAF','XD','current',2022,'https://www.daf.com/en/products-and-services/daf-model-range','https://www.daf.com/en/about-daf/daf-history/timeline'),
('eu-daf-xf','eu','DAF','XF','current',2002,'https://www.daf.com/en/products-and-services/daf-model-range','https://www.daf.com/-/media/files/news-and-media/daf-in-action-magazine/2018-02/daf-in-action-summer-2018-en-71083.pdf'),
('eu-daf-xg','eu','DAF','XG','current',2021,'https://www.daf.com/en/products-and-services/daf-model-range','https://www.daf.com/en/about-daf/daf-history/timeline'),
('eu-daf-xg-plus','eu','DAF','XG+','current',2021,'https://www.daf.com/en/products-and-services/daf-model-range','https://www.daf.com/en/about-daf/daf-history/timeline'),
('eu-daf-lf','eu','DAF','LF','used-only',2002,'https://www.daf.com/en/products-and-services/daf-model-range','https://www.verkehrsrundschau.de/nachrichten/nfz-fuhrpark/neuer-daf-xb-beerbt-lf-3436621'),
('eu-daf-cf','eu','DAF','CF','used-only',2002,'https://www.daf.com/en/products-and-services/daf-model-range','https://www.daf.com/-/media/files/news-and-media/daf-in-action-magazine/2018-02/daf-in-action-summer-2018-en-71083.pdf'),
('eu-volvo-fl','eu','Volvo','FL','current',2021,'https://www.volvotrucks.com/en-en/trucks/models.html','https://www.tuev-verband.de/fileadmin/user_upload/Content_local/2021_TUEV-Verband_TUEV_Nutzfahrzeug-Report.pdf'),
('eu-volvo-fe','eu','Volvo','FE','current',2021,'https://www.volvotrucks.com/en-en/trucks/models.html','https://www.tuev-verband.de/fileadmin/user_upload/Content_local/2021_TUEV-Verband_TUEV_Nutzfahrzeug-Report.pdf'),
('eu-volvo-fm','eu','Volvo','FM','current',2021,'https://www.volvotrucks.com/en-en/trucks/models.html','https://www.tuev-verband.de/fileadmin/user_upload/Content_local/2021_TUEV-Verband_TUEV_Nutzfahrzeug-Report.pdf'),
('eu-volvo-fmx','eu','Volvo','FMX','current',2010,'https://www.volvotrucks.com/en-en/trucks/models.html','https://www.volvotrucks.com/en-en/news-stories/press-releases/2020/oct/volvo-trucks-celebrates-ten-years-in-the-construction-industry.html'),
('eu-volvo-fh','eu','Volvo','FH','current',2000,'https://www.volvotrucks.com/en-en/trucks/models.html','https://www.tuev-verband.de/fileadmin/user_upload/Content_local/2021_TUEV-Verband_TUEV_Nutzfahrzeug-Report.pdf'),
('eu-volvo-fh16','eu','Volvo','FH16','current',2021,'https://www.volvotrucks.com/en-en/trucks/models.html','https://www.volvotrucks.com/en-en/trucks/models/volvo-fh16.html'),
('eu-renault-trucks-d','eu','Renault Trucks','D','current',2013,'https://www.renault-trucks.co.uk/product/our-diesel-range','https://transport-online.de/galerien/renault-trucks-praesentation-der-neuen-baureihen-1890.html'),
('eu-renault-trucks-d-wide','eu','Renault Trucks','D Wide','current',2013,'https://www.renault-trucks.co.uk/product/our-diesel-range','https://transport-online.de/galerien/renault-trucks-praesentation-der-neuen-baureihen-1890.html'),
('eu-renault-trucks-c','eu','Renault Trucks','C','current',2013,'https://www.renault-trucks.co.uk/product/our-diesel-range','https://www.renault-trucks.com/en/newsroom/press-releases/renault-trucks-t-t-high-c-k-evolution-2021-more-comfortable-reliable-and'),
('eu-renault-trucks-k','eu','Renault Trucks','K','current',2013,'https://www.renault-trucks.co.uk/product/our-diesel-range','https://www.renault-trucks.com/en/newsroom/press-releases/renault-trucks-t-t-high-c-k-evolution-2021-more-comfortable-reliable-and'),
('eu-renault-trucks-t','eu','Renault Trucks','T','current',2013,'https://www.renault-trucks.co.uk/product/our-diesel-range','https://www.renault-trucks.com/en/newsroom/press-releases/renault-trucks-t-t-high-c-k-evolution-2021-more-comfortable-reliable-and'),
('eu-renault-trucks-t-high','eu','Renault Trucks','T High','current',2021,'https://www.renault-trucks.co.uk/product/our-diesel-range','https://www.renault-trucks.com/en/newsroom/press-releases/renault-trucks-t-t-high-c-k-evolution-2021-more-comfortable-reliable-and'),
('eu-renault-trucks-midlum','eu','Renault Trucks','Midlum','used-only',2013,'https://www.renault-trucks.co.uk/product/our-diesel-range','https://transport-online.de/galerien/renault-trucks-praesentation-der-neuen-baureihen-1890.html'),
('eu-renault-trucks-premium','eu','Renault Trucks','Premium','used-only',2000,'https://www.renault-trucks.co.uk/product/our-diesel-range','https://www.trucker.de/nachrichten/transport/das-sind-die-neuen-renault-trucks-2429631'),
('eu-renault-trucks-magnum','eu','Renault Trucks','Magnum','used-only',2013,'https://www.renault-trucks.co.uk/product/our-diesel-range','https://transport-online.de/galerien/renault-trucks-praesentation-der-neuen-baureihen-1890.html'),
('eu-renault-trucks-kerax','eu','Renault Trucks','Kerax','used-only',2013,'https://www.renault-trucks.co.uk/product/our-diesel-range','https://transport-online.de/galerien/renault-trucks-praesentation-der-neuen-baureihen-1890.html'),
('eu-scania-l-series','eu','Scania','L-series','current',2017,'https://www.scania.com/group/en/home/products-and-services/trucks/gas-truck.html','https://www.scania.com/group/en/home/newsroom/news/2017/lowering-threshold-for-urban-deliveries.html'),
('eu-scania-p-series','eu','Scania','P-series','current',2017,'https://www.scania.com/group/en/home/products-and-services/trucks/gas-truck.html','https://www.scania.com/group/en/home/about-scania/heritage/corporate-milestones/2017-the-xt-range-introduced.html'),
('eu-scania-g-series','eu','Scania','G-series','current',2017,'https://www.scania.com/group/en/home/products-and-services/trucks/gas-truck.html','https://www.scania.com/group/en/home/about-scania/heritage/corporate-milestones/2017-the-xt-range-introduced.html'),
('eu-scania-r-series','eu','Scania','R-series','current',2016,'https://www.scania.com/group/en/home/products-and-services/trucks/gas-truck.html','https://publish-prod.bbp.aem-cloud.scania.com/trucks/en/help/searching-for-information/terms-and-abbreviations.html'),
('eu-scania-s-series','eu','Scania','S-series','current',2016,'https://www.scania.com/group/en/home/products-and-services/trucks/gas-truck.html','https://publish-prod.bbp.aem-cloud.scania.com/trucks/en/help/searching-for-information/terms-and-abbreviations.html'),
('eu-scania-4-series','eu','Scania','4-series','used-only',2000,'https://www.scania.com/group/en/home/products-and-services/trucks/gas-truck.html','https://www.scania.com/group/en/home/about-scania/heritage/corporate-milestones/1995-4-series-line-up-unveiled.html'),
('eu-iveco-eurocargo','eu','Iveco','Eurocargo','current',2000,'https://www.iveco.com/germany/New-IVECO-Range-2026/Der-neue-IVECO-Eurocargo?cat=All+vehicles','https://www.iveco.com/czech/press-room/kit/Documents/Eurocargo/eurocargo_press.pdf'),
('eu-iveco-s-way','eu','Iveco','S-Way','current',2019,'https://www.iveco.com/germany/Aufgaben/Off-road','https://www.iveco.com/spain/Descubre-IVECO/Sala-prensa/Nota-de-prensa/2022/Las-siete-novedades-que-marcan-la-diferencia-del-nuevo-vehiculo-IVECO-S-WAY-'),
('eu-iveco-x-way','eu','Iveco','X-Way','current',2021,'https://www.iveco.com/germany/Aufgaben/Off-road','https://www.iveco.com/germany/iveco-entdecken/Pressebereich/Presseinformation/2021/iveco-t-way'),
('eu-iveco-t-way','eu','Iveco','T-Way','current',2021,'https://www.iveco.com/germany/Aufgaben/Off-road','https://www.iveco.com/germany/iveco-entdecken/Pressebereich/Presseinformation/2021/iveco-t-way'),
('eu-iveco-stralis','eu','Iveco','Stralis','used-only',2019,'https://www.iveco.com/germany/Aufgaben/Off-road','https://www.iveco.com/spain/Descubre-IVECO/Sala-prensa/Nota-de-prensa/2022/Las-siete-novedades-que-marcan-la-diferencia-del-nuevo-vehiculo-IVECO-S-WAY-'),
('eu-iveco-trakker','eu','Iveco','Trakker','used-only',2021,'https://www.iveco.com/germany/Aufgaben/Off-road','https://www.iveco.com/germany/iveco-entdecken/Pressebereich/Presseinformation/2021/iveco-t-way'),
('eu-fuso-canter-7c15','eu','FUSO','Canter 7C15','current',2026,'https://www.fuso-trucks.com/de/produkte/canter/8-55-tonnen/','https://www.fuso-trucks.com/de/produkte/canter/8-55-tonnen/'),
('eu-fuso-canter-7c18','eu','FUSO','Canter 7C18','current',2026,'https://www.fuso-trucks.com/de/produkte/canter/8-55-tonnen/','https://www.fuso-trucks.com/de/produkte/canter/8-55-tonnen/'),
('na-isuzu-nqr','na','Isuzu','NQR','current',2019,'https://www.isuzucv.com/en/app/site/pdf?file=2026_Pocket_Guide.pdf','https://www.isuzucv.com/en/app/site/pdf?file=full_line_brochure.pdf'),
('na-isuzu-nrr','na','Isuzu','NRR','current',2019,'https://www.isuzucv.com/en/app/site/pdf?file=2026_Pocket_Guide.pdf','https://www.isuzucv.com/en/app/site/pdf?file=full_line_brochure.pdf'),
('na-isuzu-ftr','na','Isuzu','FTR','current',2026,'https://www.isuzucv.com/en/app/site/pdf?file=2026_Pocket_Guide.pdf','https://www.isuzucv.com/en/app/site/pdf?file=2026F-Series_specs.pdf'),
('na-isuzu-fvr','na','Isuzu','FVR','current',2026,'https://www.isuzucv.com/en/app/site/pdf?file=2026_Pocket_Guide.pdf','https://www.isuzucv.com/en/app/site/pdf?file=2026F-Series_specs.pdf'),
('na-ford-f-550-chassis-cab','na','Ford','F-550 Chassis Cab','current',2026,'https://www.ford.com/f-series/gallery/','https://www.ford.com/f-series/gallery/'),
('na-ford-f-600-chassis-cab','na','Ford','F-600 Chassis Cab','current',2026,'https://www.ford.com/f-series/gallery/','https://www.ford.com/f-series/gallery/'),
('na-ford-f-650','na','Ford','F-650','current',2019,'https://www.ford.com/f-series/gallery/','https://www.ford.com/cmslibs/content/dam/brand_ford/en_us/brand/resources/general/pdf/brochures/19_650_750_Accessiblity_full.pdf'),
('na-ford-f-750','na','Ford','F-750','current',2019,'https://www.ford.com/f-series/gallery/','https://www.ford.com/cmslibs/content/dam/brand_ford/en_us/brand/resources/general/pdf/brochures/19_650_750_Accessiblity_full.pdf'),
('na-freightliner-m2-106-plus','na','Freightliner','M2 106 Plus','current',2023,'https://www.freightliner.com/trucks/','https://northamerica.daimlertruck.com/news-stories/2022/freightliner-upgrades-industry-favorite-models-in-new-plus-series'),
('na-freightliner-m2-112-plus','na','Freightliner','M2 112 Plus','current',2023,'https://www.freightliner.com/trucks/','https://northamerica.daimlertruck.com/news-stories/2022/freightliner-upgrades-industry-favorite-models-in-new-plus-series'),
('na-freightliner-108sd-plus','na','Freightliner','108SD Plus','current',2023,'https://www.freightliner.com/trucks/108sd-plus/','https://northamerica.daimlertruck.com/news-stories/2022/freightliner-upgrades-industry-favorite-models-in-new-plus-series'),
('na-freightliner-114sd-plus','na','Freightliner','114SD Plus','current',2023,'https://www.freightliner.com/trucks/114sd-plus/specifications/','https://northamerica.daimlertruck.com/news-stories/2022/freightliner-upgrades-industry-favorite-models-in-new-plus-series'),
('na-freightliner-cascadia','na','Freightliner','Cascadia','current',2007,'https://www.freightliner.com/trucks/','https://www.freightliner.com/why-freightliner/a-tradition-of-innovation/background-a-tradition-of-innovation/'),
('na-freightliner-m2-106-pre-plus','na','Freightliner','M2 106 (pre-Plus)','used-only',2015,'https://www.freightliner.com/trucks/','https://dtnacontent-dtna.prd.freightliner.com/content/dam/enterprise/documents/SmartPlex_InfoGuide%20122015.pdf'),
('na-freightliner-m2-112-pre-plus','na','Freightliner','M2 112 (pre-Plus)','used-only',2015,'https://www.freightliner.com/trucks/','https://dtnacontent-dtna.prd.freightliner.com/content/dam/enterprise/documents/SmartPlex_InfoGuide%20122015.pdf'),
('na-kenworth-t180','na','Kenworth','T180','current',2021,'https://kenworth.anthology-digital.com/trucks/','https://www.kenworth.com/media/1zffc4ui/t180-t-280-single-page-flyer-04-15-2021.pdf'),
('na-kenworth-t280','na','Kenworth','T280','current',2021,'https://kenworth.anthology-digital.com/trucks/','https://www.kenworth.com/media/1zffc4ui/t180-t-280-single-page-flyer-04-15-2021.pdf'),
('na-kenworth-t380','na','Kenworth','T380','current',2021,'https://kenworth.anthology-digital.com/trucks/','https://www.oemoffhighway.com/market-analysis/trends/news/21366312/kenworth-revamps-mediumduty-product-lineup'),
('na-kenworth-t480','na','Kenworth','T480','current',2021,'https://kenworth.anthology-digital.com/trucks/','https://www.oemoffhighway.com/market-analysis/trends/news/21366312/kenworth-revamps-mediumduty-product-lineup'),
('na-kenworth-t680','na','Kenworth','T680','current',2012,'https://kenworth.anthology-digital.com/trucks/','https://www.kenworth.com/media/oylf5riy/20120321_kenworth-2520t680.pdf'),
('na-kenworth-t880','na','Kenworth','T880','current',2025,'https://kenworth.anthology-digital.com/trucks/','https://www.kenworth.com/media/wrwfz0j4/kenworth-cpo-brochure2.pdf'),
('na-kenworth-w990','na','Kenworth','W990','current',2025,'https://kenworth.anthology-digital.com/trucks/','https://www.kenworth.com/media/wrwfz0j4/kenworth-cpo-brochure2.pdf'),
('na-kenworth-t660','na','Kenworth','T660','used-only',2006,'https://kenworth.anthology-digital.com/trucks/','https://www.kenworth.com/media/p2hnrueq/t660-farewell-1.pdf'),
('na-peterbilt-535','na','Peterbilt','535','current',2021,'https://www.peterbilt.com/trucks/','https://www.fleetowner.com/equipment/trucks-trailers/media-gallery/21160621/peterbilt-unveils-new-medium-duty-line'),
('na-peterbilt-536','na','Peterbilt','536','current',2021,'https://www.peterbilt.com/trucks/','https://www.fleetowner.com/equipment/trucks-trailers/media-gallery/21160621/peterbilt-unveils-new-medium-duty-line'),
('na-peterbilt-537','na','Peterbilt','537','current',2021,'https://www.peterbilt.com/trucks/','https://www.fleetowner.com/equipment/trucks-trailers/media-gallery/21160621/peterbilt-unveils-new-medium-duty-line'),
('na-peterbilt-548','na','Peterbilt','548','current',2021,'https://www.peterbilt.com/trucks/','https://www.fleetowner.com/equipment/trucks-trailers/media-gallery/21160621/peterbilt-unveils-new-medium-duty-line'),
('na-peterbilt-579','na','Peterbilt','579','current',2012,'https://www.peterbilt.com/trucks/','https://www.peterbilt.com/why-peterbilt/pride-and-class'),
('na-peterbilt-567','na','Peterbilt','567','current',2022,'https://www.peterbilt.com/trucks/','https://www.peterbilt.com/static-assets/documents/resources/heavy_duty_body_builder_manual.pdf'),
('na-peterbilt-589','na','Peterbilt','589','current',2024,'https://www.peterbilt.com/trucks/','https://www.peterbilt.com/news-and-events/press-releases/peterbilt-legendary-model-589-now-available-for-order-production-begins-january-2024'),
('na-peterbilt-389','na','Peterbilt','389','used-only',2006,'https://www.peterbilt.com/trucks/','https://www.peterbilt.com/trucks/commemorative/389'),
('na-peterbilt-379','na','Peterbilt','379','used-only',2000,'https://www.peterbilt.com/trucks/','https://www.peterbilt.com/why-peterbilt/pride-and-class'),
('na-international-cv','na','International','CV','current',2026,'https://www.international.com/configurator','https://www.international.com/configurator'),
('na-international-mv','na','International','MV','current',2021,'https://www.international.com/configurator','https://www.autotransporte.mx/navistar/expone-navistar-atributos-de-nuevas-cabinas-de-los-camiones-international/'),
('na-international-hv','na','International','HV','current',2021,'https://www.international.com/configurator','https://www.autotransporte.mx/navistar/expone-navistar-atributos-de-nuevas-cabinas-de-los-camiones-international/'),
('na-international-lt','na','International','LT','current',2021,'https://www.international.com/configurator','https://www.autotransporte.mx/navistar/expone-navistar-atributos-de-nuevas-cabinas-de-los-camiones-international/'),
('na-international-rh','na','International','RH','current',2026,'https://www.international.com/configurator','https://www.international.com/configurator'),
('na-international-hx','na','International','HX','current',2026,'https://www.international.com/configurator','https://www.international.com/configurator'),
('na-international-durastar','na','International','DuraStar','used-only',2008,'https://www.international.com/configurator','https://news.international.com/news?item=122'),
('na-international-prostar','na','International','ProStar','used-only',2008,'https://www.international.com/configurator','https://news.international.com/news?asPDF=1&item=78'),
('na-international-workstar','na','International','WorkStar','used-only',2008,'https://www.international.com/configurator','https://news.international.com/news?asPDF=1&item=78'),
('na-mack-md','na','Mack','MD','current',2020,'https://www.macktrucks.com/trucks/','https://www.macktrucks.com/media/files/bulldog-magazine/bulldog-1221-final-singles.pdf'),
('na-mack-granite','na','Mack','Granite','current',2026,'https://www.macktrucks.com/trucks/','https://www.macktrucks.com/trucks/'),
('na-mack-anthem','na','Mack','Anthem','current',2026,'https://www.macktrucks.com/trucks/','https://www.macktrucks.com/trucks/'),
('na-mack-pinnacle','na','Mack','Pinnacle','current',2026,'https://www.macktrucks.com/trucks/','https://www.macktrucks.com/trucks/'),
('na-mack-pioneer','na','Mack','Pioneer','current',2025,'https://www.macktrucks.com/trucks/','https://www.macktrucks.com/mack-news/2025/mack-trucks-begins-production-of-all-new-mack-pioneer-at-lehigh-valley-operations'),
('na-volvo-vnl','na','Volvo','VNL','current',2017,'https://www.volvotrucks.us/trucks/','https://www.volvogroup.com/en/news-and-media/news/2017/jul/news-2613536.html'),
('na-volvo-vnr','na','Volvo','VNR','current',2026,'https://www.volvotrucks.us/trucks/','https://www.volvotrucks.us/trucks/'),
('na-volvo-vhd','na','Volvo','VHD','current',2026,'https://www.volvotrucks.us/trucks/','https://www.volvotrucks.us/trucks/'),
('na-western-star-47x','na','Western Star','47X','current',2026,'https://www.westernstartrucks.com/trucks/','https://www.westernstartrucks.com/trucks/'),
('na-western-star-49x','na','Western Star','49X','current',2020,'https://www.westernstartrucks.com/trucks/','https://www.westernstartrucks.com/trucks/');
INSERT INTO tractopia.truck_models(code,family_code,world_id,truck_class,body_type,payload_t,capacity,trailer_payload_t,coupling,reference_price,durability,maintenance_factor) VALUES
('eu-mercedes-benz-atego-light-rigid-dry-box','eu-mercedes-benz-atego','eu','light-rigid','dry-box',4,24,NULL,'none',55600,82,1),
('eu-mercedes-benz-atego-light-rigid-refrigerated','eu-mercedes-benz-atego','eu','light-rigid','refrigerated',3,18,NULL,'none',69600,81,1.15),
('eu-mercedes-benz-atego-light-rigid-industrial-flatbed','eu-mercedes-benz-atego','eu','light-rigid','industrial-flatbed',4,15,NULL,'none',51400,84,1),
('eu-mercedes-benz-atego-medium-rigid-dry-box','eu-mercedes-benz-atego','eu','medium-rigid','dry-box',6,40,NULL,'none',81300,85,1),
('eu-mercedes-benz-atego-medium-rigid-refrigerated','eu-mercedes-benz-atego','eu','medium-rigid','refrigerated',5,33,NULL,'none',99500,84,1.12),
('eu-mercedes-benz-atego-medium-rigid-industrial-flatbed','eu-mercedes-benz-atego','eu','medium-rigid','industrial-flatbed',6,25,NULL,'none',76000,87,1),
('eu-mercedes-benz-actros-heavy-rigid-dry-box','eu-mercedes-benz-actros','eu','heavy-rigid','dry-box',10,55,12,'drawbar',122000,89,1),
('eu-mercedes-benz-actros-heavy-rigid-refrigerated','eu-mercedes-benz-actros','eu','heavy-rigid','refrigerated',9,46,NULL,'none',147700,87,1.12),
('eu-mercedes-benz-actros-heavy-rigid-industrial-flatbed','eu-mercedes-benz-actros','eu','heavy-rigid','industrial-flatbed',12,35,NULL,'none',115600,90,1.05),
('eu-mercedes-benz-actros-standard-tractor-none-24','eu-mercedes-benz-actros','eu','standard-tractor','none',24,NULL,24,'semi',126300,89,1),
('eu-mercedes-benz-actros-long-distance-tractor-none-26','eu-mercedes-benz-actros','eu','long-distance-tractor','none',26,NULL,26,'semi',155200,92,0.95),
('eu-mercedes-benz-actros-long-distance-tractor-none-24','eu-mercedes-benz-actros','eu','long-distance-tractor','none',24,NULL,24,'semi',163700,94,0.95),
('eu-mercedes-benz-actros-heavy-duty-tractor-none-45','eu-mercedes-benz-actros','eu','heavy-duty-tractor','none',45,NULL,45,'semi',198000,95,1.3),
('eu-mercedes-benz-actros-heavy-duty-tractor-none-60','eu-mercedes-benz-actros','eu','heavy-duty-tractor','none',60,NULL,60,'semi',246100,97,1.48),
('eu-mercedes-benz-arocs-heavy-rigid-dry-box','eu-mercedes-benz-arocs','eu','heavy-rigid','dry-box',10,55,NULL,'none',122000,89,1),
('eu-mercedes-benz-arocs-heavy-rigid-refrigerated','eu-mercedes-benz-arocs','eu','heavy-rigid','refrigerated',9,46,NULL,'none',147700,87,1.12),
('eu-mercedes-benz-arocs-heavy-rigid-industrial-flatbed','eu-mercedes-benz-arocs','eu','heavy-rigid','industrial-flatbed',12,35,NULL,'none',115600,90,1.05),
('eu-mercedes-benz-arocs-heavy-rigid-construction-tipper','eu-mercedes-benz-arocs','eu','heavy-rigid','construction-tipper',12,12,NULL,'none',129500,92,1.12),
('eu-mercedes-benz-arocs-heavy-rigid-recycling-body','eu-mercedes-benz-arocs','eu','heavy-rigid','recycling-body',10,24,NULL,'none',145500,90,1.18),
('eu-mercedes-benz-arocs-heavy-duty-tractor-none-45','eu-mercedes-benz-arocs','eu','heavy-duty-tractor','none',45,NULL,45,'semi',198000,95,1.3),
('eu-mercedes-benz-arocs-heavy-duty-tractor-none-60','eu-mercedes-benz-arocs','eu','heavy-duty-tractor','none',60,NULL,60,'semi',246100,97,1.48),
('eu-mercedes-benz-axor-heavy-rigid-dry-box','eu-mercedes-benz-axor','eu','heavy-rigid','dry-box',10,55,NULL,'none',122000,89,1),
('eu-mercedes-benz-axor-heavy-rigid-refrigerated','eu-mercedes-benz-axor','eu','heavy-rigid','refrigerated',9,46,NULL,'none',147700,87,1.12),
('eu-mercedes-benz-axor-heavy-rigid-industrial-flatbed','eu-mercedes-benz-axor','eu','heavy-rigid','industrial-flatbed',12,35,NULL,'none',115600,90,1.05),
('eu-mercedes-benz-axor-standard-tractor-none-24','eu-mercedes-benz-axor','eu','standard-tractor','none',24,NULL,24,'semi',126300,89,1),
('eu-mercedes-benz-axor-long-distance-tractor-none-26','eu-mercedes-benz-axor','eu','long-distance-tractor','none',26,NULL,26,'semi',155200,92,0.95),
('eu-mercedes-benz-axor-long-distance-tractor-none-24','eu-mercedes-benz-axor','eu','long-distance-tractor','none',24,NULL,24,'semi',163700,94,0.95),
('eu-man-tgl-light-rigid-dry-box','eu-man-tgl','eu','light-rigid','dry-box',4,24,NULL,'none',52000,80,1),
('eu-man-tgl-light-rigid-refrigerated','eu-man-tgl','eu','light-rigid','refrigerated',3,18,NULL,'none',65000,79,1.15),
('eu-man-tgl-light-rigid-industrial-flatbed','eu-man-tgl','eu','light-rigid','industrial-flatbed',4,15,NULL,'none',48000,82,1),
('eu-man-tgl-medium-rigid-dry-box','eu-man-tgl','eu','medium-rigid','dry-box',6,40,NULL,'none',76000,83,1),
('eu-man-tgl-medium-rigid-refrigerated','eu-man-tgl','eu','medium-rigid','refrigerated',5,33,NULL,'none',93000,82,1.12),
('eu-man-tgl-medium-rigid-industrial-flatbed','eu-man-tgl','eu','medium-rigid','industrial-flatbed',6,25,NULL,'none',71000,85,1),
('eu-man-tgm-medium-rigid-dry-box','eu-man-tgm','eu','medium-rigid','dry-box',6,40,NULL,'none',76000,83,1),
('eu-man-tgm-medium-rigid-refrigerated','eu-man-tgm','eu','medium-rigid','refrigerated',5,33,NULL,'none',93000,82,1.12),
('eu-man-tgm-medium-rigid-industrial-flatbed','eu-man-tgm','eu','medium-rigid','industrial-flatbed',6,25,NULL,'none',71000,85,1),
('eu-man-tgm-heavy-rigid-dry-box','eu-man-tgm','eu','heavy-rigid','dry-box',10,55,12,'drawbar',114000,87,1),
('eu-man-tgm-heavy-rigid-refrigerated','eu-man-tgm','eu','heavy-rigid','refrigerated',9,46,NULL,'none',138000,85,1.12),
('eu-man-tgm-heavy-rigid-industrial-flatbed','eu-man-tgm','eu','heavy-rigid','industrial-flatbed',12,35,NULL,'none',108000,88,1.05),
('eu-man-tgm-heavy-rigid-construction-tipper','eu-man-tgm','eu','heavy-rigid','construction-tipper',12,12,NULL,'none',121000,90,1.12),
('eu-man-tgm-heavy-rigid-recycling-body','eu-man-tgm','eu','heavy-rigid','recycling-body',10,24,NULL,'none',136000,88,1.18),
('eu-man-tgs-heavy-rigid-dry-box','eu-man-tgs','eu','heavy-rigid','dry-box',10,55,NULL,'none',114000,87,1),
('eu-man-tgs-heavy-rigid-refrigerated','eu-man-tgs','eu','heavy-rigid','refrigerated',9,46,NULL,'none',138000,85,1.12),
('eu-man-tgs-heavy-rigid-industrial-flatbed','eu-man-tgs','eu','heavy-rigid','industrial-flatbed',12,35,NULL,'none',108000,88,1.05),
('eu-man-tgs-heavy-rigid-construction-tipper','eu-man-tgs','eu','heavy-rigid','construction-tipper',12,12,NULL,'none',121000,90,1.12),
('eu-man-tgs-heavy-rigid-recycling-body','eu-man-tgs','eu','heavy-rigid','recycling-body',10,24,NULL,'none',136000,88,1.18),
('eu-man-tgs-standard-tractor-none-24','eu-man-tgs','eu','standard-tractor','none',24,NULL,24,'semi',118000,87,1),
('eu-man-tgs-heavy-duty-tractor-none-45','eu-man-tgs','eu','heavy-duty-tractor','none',45,NULL,45,'semi',185000,93,1.3),
('eu-man-tgx-standard-tractor-none-24','eu-man-tgx','eu','standard-tractor','none',24,NULL,24,'semi',118000,87,1),
('eu-man-tgx-long-distance-tractor-none-26','eu-man-tgx','eu','long-distance-tractor','none',26,NULL,26,'semi',145000,90,0.95),
('eu-man-tgx-long-distance-tractor-none-24','eu-man-tgx','eu','long-distance-tractor','none',24,NULL,24,'semi',153000,92,0.95),
('eu-man-tgx-heavy-duty-tractor-none-45','eu-man-tgx','eu','heavy-duty-tractor','none',45,NULL,45,'semi',185000,93,1.3),
('eu-man-tgx-heavy-duty-tractor-none-60','eu-man-tgx','eu','heavy-duty-tractor','none',60,NULL,60,'semi',230000,95,1.48),
('eu-daf-xb-light-rigid-dry-box','eu-daf-xb','eu','light-rigid','dry-box',4,24,NULL,'none',52000,80,1),
('eu-daf-xb-light-rigid-refrigerated','eu-daf-xb','eu','light-rigid','refrigerated',3,18,NULL,'none',65000,79,1.15),
('eu-daf-xb-light-rigid-industrial-flatbed','eu-daf-xb','eu','light-rigid','industrial-flatbed',4,15,NULL,'none',48000,82,1),
('eu-daf-xb-medium-rigid-dry-box','eu-daf-xb','eu','medium-rigid','dry-box',6,40,NULL,'none',76000,83,1),
('eu-daf-xb-medium-rigid-refrigerated','eu-daf-xb','eu','medium-rigid','refrigerated',5,33,NULL,'none',93000,82,1.12),
('eu-daf-xb-medium-rigid-industrial-flatbed','eu-daf-xb','eu','medium-rigid','industrial-flatbed',6,25,NULL,'none',71000,85,1),
('eu-daf-xd-heavy-rigid-dry-box','eu-daf-xd','eu','heavy-rigid','dry-box',10,55,12,'drawbar',114000,87,1),
('eu-daf-xd-heavy-rigid-refrigerated','eu-daf-xd','eu','heavy-rigid','refrigerated',9,46,NULL,'none',138000,85,1.12),
('eu-daf-xd-heavy-rigid-industrial-flatbed','eu-daf-xd','eu','heavy-rigid','industrial-flatbed',12,35,NULL,'none',108000,88,1.05),
('eu-daf-xd-heavy-rigid-construction-tipper','eu-daf-xd','eu','heavy-rigid','construction-tipper',12,12,NULL,'none',121000,90,1.12),
('eu-daf-xd-heavy-rigid-recycling-body','eu-daf-xd','eu','heavy-rigid','recycling-body',10,24,NULL,'none',136000,88,1.18),
('eu-daf-xd-standard-tractor-none-24','eu-daf-xd','eu','standard-tractor','none',24,NULL,24,'semi',118000,87,1),
('eu-daf-xf-standard-tractor-none-24','eu-daf-xf','eu','standard-tractor','none',24,NULL,24,'semi',118000,87,1),
('eu-daf-xf-long-distance-tractor-none-26','eu-daf-xf','eu','long-distance-tractor','none',26,NULL,26,'semi',145000,90,0.95),
('eu-daf-xf-long-distance-tractor-none-24','eu-daf-xf','eu','long-distance-tractor','none',24,NULL,24,'semi',153000,92,0.95),
('eu-daf-xg-long-distance-tractor-none-26','eu-daf-xg','eu','long-distance-tractor','none',26,NULL,26,'semi',145000,90,0.95),
('eu-daf-xg-long-distance-tractor-none-24','eu-daf-xg','eu','long-distance-tractor','none',24,NULL,24,'semi',153000,92,0.95),
('eu-daf-xg-plus-long-distance-tractor-none-26','eu-daf-xg-plus','eu','long-distance-tractor','none',26,NULL,26,'semi',145000,90,0.95),
('eu-daf-xg-plus-long-distance-tractor-none-24','eu-daf-xg-plus','eu','long-distance-tractor','none',24,NULL,24,'semi',153000,92,0.95),
('eu-daf-lf-light-rigid-dry-box','eu-daf-lf','eu','light-rigid','dry-box',4,24,NULL,'none',52000,80,1),
('eu-daf-lf-light-rigid-refrigerated','eu-daf-lf','eu','light-rigid','refrigerated',3,18,NULL,'none',65000,79,1.15),
('eu-daf-lf-light-rigid-industrial-flatbed','eu-daf-lf','eu','light-rigid','industrial-flatbed',4,15,NULL,'none',48000,82,1),
('eu-daf-lf-medium-rigid-dry-box','eu-daf-lf','eu','medium-rigid','dry-box',6,40,NULL,'none',76000,83,1),
('eu-daf-lf-medium-rigid-refrigerated','eu-daf-lf','eu','medium-rigid','refrigerated',5,33,NULL,'none',93000,82,1.12),
('eu-daf-lf-medium-rigid-industrial-flatbed','eu-daf-lf','eu','medium-rigid','industrial-flatbed',6,25,NULL,'none',71000,85,1),
('eu-daf-cf-heavy-rigid-dry-box','eu-daf-cf','eu','heavy-rigid','dry-box',10,55,NULL,'none',114000,87,1),
('eu-daf-cf-heavy-rigid-refrigerated','eu-daf-cf','eu','heavy-rigid','refrigerated',9,46,NULL,'none',138000,85,1.12),
('eu-daf-cf-heavy-rigid-industrial-flatbed','eu-daf-cf','eu','heavy-rigid','industrial-flatbed',12,35,NULL,'none',108000,88,1.05),
('eu-daf-cf-standard-tractor-none-24','eu-daf-cf','eu','standard-tractor','none',24,NULL,24,'semi',118000,87,1),
('eu-daf-cf-long-distance-tractor-none-26','eu-daf-cf','eu','long-distance-tractor','none',26,NULL,26,'semi',145000,90,0.95),
('eu-daf-cf-long-distance-tractor-none-24','eu-daf-cf','eu','long-distance-tractor','none',24,NULL,24,'semi',153000,92,0.95),
('eu-volvo-fl-light-rigid-dry-box','eu-volvo-fl','eu','light-rigid','dry-box',4,24,NULL,'none',55600,82,1),
('eu-volvo-fl-light-rigid-refrigerated','eu-volvo-fl','eu','light-rigid','refrigerated',3,18,NULL,'none',69600,81,1.15),
('eu-volvo-fl-light-rigid-industrial-flatbed','eu-volvo-fl','eu','light-rigid','industrial-flatbed',4,15,NULL,'none',51400,84,1),
('eu-volvo-fl-medium-rigid-dry-box','eu-volvo-fl','eu','medium-rigid','dry-box',6,40,NULL,'none',81300,85,1),
('eu-volvo-fl-medium-rigid-refrigerated','eu-volvo-fl','eu','medium-rigid','refrigerated',5,33,NULL,'none',99500,84,1.12),
('eu-volvo-fl-medium-rigid-industrial-flatbed','eu-volvo-fl','eu','medium-rigid','industrial-flatbed',6,25,NULL,'none',76000,87,1),
('eu-volvo-fe-medium-rigid-dry-box','eu-volvo-fe','eu','medium-rigid','dry-box',6,40,NULL,'none',81300,85,1),
('eu-volvo-fe-medium-rigid-refrigerated','eu-volvo-fe','eu','medium-rigid','refrigerated',5,33,NULL,'none',99500,84,1.12),
('eu-volvo-fe-medium-rigid-industrial-flatbed','eu-volvo-fe','eu','medium-rigid','industrial-flatbed',6,25,NULL,'none',76000,87,1),
('eu-volvo-fe-heavy-rigid-dry-box','eu-volvo-fe','eu','heavy-rigid','dry-box',10,55,12,'drawbar',122000,89,1),
('eu-volvo-fe-heavy-rigid-refrigerated','eu-volvo-fe','eu','heavy-rigid','refrigerated',9,46,NULL,'none',147700,87,1.12),
('eu-volvo-fe-heavy-rigid-industrial-flatbed','eu-volvo-fe','eu','heavy-rigid','industrial-flatbed',12,35,NULL,'none',115600,90,1.05),
('eu-volvo-fe-heavy-rigid-construction-tipper','eu-volvo-fe','eu','heavy-rigid','construction-tipper',12,12,NULL,'none',129500,92,1.12),
('eu-volvo-fe-heavy-rigid-recycling-body','eu-volvo-fe','eu','heavy-rigid','recycling-body',10,24,NULL,'none',145500,90,1.18),
('eu-volvo-fm-heavy-rigid-dry-box','eu-volvo-fm','eu','heavy-rigid','dry-box',10,55,NULL,'none',122000,89,1),
('eu-volvo-fm-heavy-rigid-refrigerated','eu-volvo-fm','eu','heavy-rigid','refrigerated',9,46,NULL,'none',147700,87,1.12),
('eu-volvo-fm-heavy-rigid-industrial-flatbed','eu-volvo-fm','eu','heavy-rigid','industrial-flatbed',12,35,NULL,'none',115600,90,1.05),
('eu-volvo-fm-standard-tractor-none-24','eu-volvo-fm','eu','standard-tractor','none',24,NULL,24,'semi',126300,89,1),
('eu-volvo-fm-long-distance-tractor-none-26','eu-volvo-fm','eu','long-distance-tractor','none',26,NULL,26,'semi',155200,92,0.95),
('eu-volvo-fm-long-distance-tractor-none-24','eu-volvo-fm','eu','long-distance-tractor','none',24,NULL,24,'semi',163700,94,0.95),
('eu-volvo-fmx-heavy-rigid-dry-box','eu-volvo-fmx','eu','heavy-rigid','dry-box',10,55,NULL,'none',122000,89,1),
('eu-volvo-fmx-heavy-rigid-refrigerated','eu-volvo-fmx','eu','heavy-rigid','refrigerated',9,46,NULL,'none',147700,87,1.12),
('eu-volvo-fmx-heavy-rigid-industrial-flatbed','eu-volvo-fmx','eu','heavy-rigid','industrial-flatbed',12,35,NULL,'none',115600,90,1.05),
('eu-volvo-fmx-heavy-rigid-construction-tipper','eu-volvo-fmx','eu','heavy-rigid','construction-tipper',12,12,NULL,'none',129500,92,1.12),
('eu-volvo-fmx-heavy-rigid-recycling-body','eu-volvo-fmx','eu','heavy-rigid','recycling-body',10,24,NULL,'none',145500,90,1.18),
('eu-volvo-fmx-heavy-duty-tractor-none-45','eu-volvo-fmx','eu','heavy-duty-tractor','none',45,NULL,45,'semi',198000,95,1.3),
('eu-volvo-fh-standard-tractor-none-24','eu-volvo-fh','eu','standard-tractor','none',24,NULL,24,'semi',126300,89,1),
('eu-volvo-fh-long-distance-tractor-none-26','eu-volvo-fh','eu','long-distance-tractor','none',26,NULL,26,'semi',155200,92,0.95),
('eu-volvo-fh-long-distance-tractor-none-24','eu-volvo-fh','eu','long-distance-tractor','none',24,NULL,24,'semi',163700,94,0.95),
('eu-volvo-fh16-long-distance-tractor-none-26','eu-volvo-fh16','eu','long-distance-tractor','none',26,NULL,26,'semi',155200,92,0.95),
('eu-volvo-fh16-long-distance-tractor-none-24','eu-volvo-fh16','eu','long-distance-tractor','none',24,NULL,24,'semi',163700,94,0.95),
('eu-volvo-fh16-heavy-duty-tractor-none-45','eu-volvo-fh16','eu','heavy-duty-tractor','none',45,NULL,45,'semi',198000,95,1.3),
('eu-volvo-fh16-heavy-duty-tractor-none-60','eu-volvo-fh16','eu','heavy-duty-tractor','none',60,NULL,60,'semi',246100,97,1.48),
('eu-renault-trucks-d-light-rigid-dry-box','eu-renault-trucks-d','eu','light-rigid','dry-box',4,24,NULL,'none',52000,80,1),
('eu-renault-trucks-d-light-rigid-refrigerated','eu-renault-trucks-d','eu','light-rigid','refrigerated',3,18,NULL,'none',65000,79,1.15),
('eu-renault-trucks-d-light-rigid-industrial-flatbed','eu-renault-trucks-d','eu','light-rigid','industrial-flatbed',4,15,NULL,'none',48000,82,1),
('eu-renault-trucks-d-medium-rigid-dry-box','eu-renault-trucks-d','eu','medium-rigid','dry-box',6,40,NULL,'none',76000,83,1),
('eu-renault-trucks-d-medium-rigid-refrigerated','eu-renault-trucks-d','eu','medium-rigid','refrigerated',5,33,NULL,'none',93000,82,1.12),
('eu-renault-trucks-d-medium-rigid-industrial-flatbed','eu-renault-trucks-d','eu','medium-rigid','industrial-flatbed',6,25,NULL,'none',71000,85,1),
('eu-renault-trucks-d-wide-medium-rigid-dry-box','eu-renault-trucks-d-wide','eu','medium-rigid','dry-box',6,40,NULL,'none',76000,83,1),
('eu-renault-trucks-d-wide-medium-rigid-refrigerated','eu-renault-trucks-d-wide','eu','medium-rigid','refrigerated',5,33,NULL,'none',93000,82,1.12),
('eu-renault-trucks-d-wide-medium-rigid-industrial-flatbed','eu-renault-trucks-d-wide','eu','medium-rigid','industrial-flatbed',6,25,NULL,'none',71000,85,1),
('eu-renault-trucks-d-wide-heavy-rigid-dry-box','eu-renault-trucks-d-wide','eu','heavy-rigid','dry-box',10,55,12,'drawbar',114000,87,1),
('eu-renault-trucks-d-wide-heavy-rigid-refrigerated','eu-renault-trucks-d-wide','eu','heavy-rigid','refrigerated',9,46,NULL,'none',138000,85,1.12),
('eu-renault-trucks-d-wide-heavy-rigid-industrial-flatbed','eu-renault-trucks-d-wide','eu','heavy-rigid','industrial-flatbed',12,35,NULL,'none',108000,88,1.05),
('eu-renault-trucks-d-wide-heavy-rigid-construction-tipper','eu-renault-trucks-d-wide','eu','heavy-rigid','construction-tipper',12,12,NULL,'none',121000,90,1.12),
('eu-renault-trucks-d-wide-heavy-rigid-recycling-body','eu-renault-trucks-d-wide','eu','heavy-rigid','recycling-body',10,24,NULL,'none',136000,88,1.18),
('eu-renault-trucks-c-heavy-rigid-dry-box','eu-renault-trucks-c','eu','heavy-rigid','dry-box',10,55,NULL,'none',114000,87,1),
('eu-renault-trucks-c-heavy-rigid-refrigerated','eu-renault-trucks-c','eu','heavy-rigid','refrigerated',9,46,NULL,'none',138000,85,1.12),
('eu-renault-trucks-c-heavy-rigid-industrial-flatbed','eu-renault-trucks-c','eu','heavy-rigid','industrial-flatbed',12,35,NULL,'none',108000,88,1.05),
('eu-renault-trucks-c-heavy-rigid-construction-tipper','eu-renault-trucks-c','eu','heavy-rigid','construction-tipper',12,12,NULL,'none',121000,90,1.12),
('eu-renault-trucks-c-heavy-rigid-recycling-body','eu-renault-trucks-c','eu','heavy-rigid','recycling-body',10,24,NULL,'none',136000,88,1.18),
('eu-renault-trucks-c-standard-tractor-none-24','eu-renault-trucks-c','eu','standard-tractor','none',24,NULL,24,'semi',118000,87,1),
('eu-renault-trucks-c-heavy-duty-tractor-none-45','eu-renault-trucks-c','eu','heavy-duty-tractor','none',45,NULL,45,'semi',185000,93,1.3),
('eu-renault-trucks-k-heavy-rigid-construction-tipper','eu-renault-trucks-k','eu','heavy-rigid','construction-tipper',12,12,NULL,'none',121000,90,1.12),
('eu-renault-trucks-k-heavy-rigid-recycling-body','eu-renault-trucks-k','eu','heavy-rigid','recycling-body',10,24,NULL,'none',136000,88,1.18),
('eu-renault-trucks-k-heavy-duty-tractor-none-45','eu-renault-trucks-k','eu','heavy-duty-tractor','none',45,NULL,45,'semi',185000,93,1.3),
('eu-renault-trucks-k-heavy-duty-tractor-none-60','eu-renault-trucks-k','eu','heavy-duty-tractor','none',60,NULL,60,'semi',230000,95,1.48),
('eu-renault-trucks-t-standard-tractor-none-24','eu-renault-trucks-t','eu','standard-tractor','none',24,NULL,24,'semi',118000,87,1),
('eu-renault-trucks-t-long-distance-tractor-none-26','eu-renault-trucks-t','eu','long-distance-tractor','none',26,NULL,26,'semi',145000,90,0.95),
('eu-renault-trucks-t-long-distance-tractor-none-24','eu-renault-trucks-t','eu','long-distance-tractor','none',24,NULL,24,'semi',153000,92,0.95),
('eu-renault-trucks-t-high-long-distance-tractor-none-26','eu-renault-trucks-t-high','eu','long-distance-tractor','none',26,NULL,26,'semi',145000,90,0.95),
('eu-renault-trucks-t-high-long-distance-tractor-none-24','eu-renault-trucks-t-high','eu','long-distance-tractor','none',24,NULL,24,'semi',153000,92,0.95),
('eu-renault-trucks-midlum-light-rigid-dry-box','eu-renault-trucks-midlum','eu','light-rigid','dry-box',4,24,NULL,'none',52000,80,1),
('eu-renault-trucks-midlum-light-rigid-refrigerated','eu-renault-trucks-midlum','eu','light-rigid','refrigerated',3,18,NULL,'none',65000,79,1.15),
('eu-renault-trucks-midlum-light-rigid-industrial-flatbed','eu-renault-trucks-midlum','eu','light-rigid','industrial-flatbed',4,15,NULL,'none',48000,82,1),
('eu-renault-trucks-midlum-medium-rigid-dry-box','eu-renault-trucks-midlum','eu','medium-rigid','dry-box',6,40,NULL,'none',76000,83,1),
('eu-renault-trucks-midlum-medium-rigid-refrigerated','eu-renault-trucks-midlum','eu','medium-rigid','refrigerated',5,33,NULL,'none',93000,82,1.12),
('eu-renault-trucks-midlum-medium-rigid-industrial-flatbed','eu-renault-trucks-midlum','eu','medium-rigid','industrial-flatbed',6,25,NULL,'none',71000,85,1),
('eu-renault-trucks-premium-heavy-rigid-dry-box','eu-renault-trucks-premium','eu','heavy-rigid','dry-box',10,55,NULL,'none',114000,87,1),
('eu-renault-trucks-premium-heavy-rigid-refrigerated','eu-renault-trucks-premium','eu','heavy-rigid','refrigerated',9,46,NULL,'none',138000,85,1.12),
('eu-renault-trucks-premium-heavy-rigid-industrial-flatbed','eu-renault-trucks-premium','eu','heavy-rigid','industrial-flatbed',12,35,NULL,'none',108000,88,1.05),
('eu-renault-trucks-premium-standard-tractor-none-24','eu-renault-trucks-premium','eu','standard-tractor','none',24,NULL,24,'semi',118000,87,1),
('eu-renault-trucks-premium-long-distance-tractor-none-26','eu-renault-trucks-premium','eu','long-distance-tractor','none',26,NULL,26,'semi',145000,90,0.95),
('eu-renault-trucks-premium-long-distance-tractor-none-24','eu-renault-trucks-premium','eu','long-distance-tractor','none',24,NULL,24,'semi',153000,92,0.95),
('eu-renault-trucks-magnum-long-distance-tractor-none-26','eu-renault-trucks-magnum','eu','long-distance-tractor','none',26,NULL,26,'semi',145000,90,0.95),
('eu-renault-trucks-magnum-long-distance-tractor-none-24','eu-renault-trucks-magnum','eu','long-distance-tractor','none',24,NULL,24,'semi',153000,92,0.95),
('eu-renault-trucks-kerax-heavy-rigid-dry-box','eu-renault-trucks-kerax','eu','heavy-rigid','dry-box',10,55,NULL,'none',114000,87,1),
('eu-renault-trucks-kerax-heavy-rigid-refrigerated','eu-renault-trucks-kerax','eu','heavy-rigid','refrigerated',9,46,NULL,'none',138000,85,1.12),
('eu-renault-trucks-kerax-heavy-rigid-industrial-flatbed','eu-renault-trucks-kerax','eu','heavy-rigid','industrial-flatbed',12,35,NULL,'none',108000,88,1.05),
('eu-renault-trucks-kerax-heavy-rigid-construction-tipper','eu-renault-trucks-kerax','eu','heavy-rigid','construction-tipper',12,12,NULL,'none',121000,90,1.12),
('eu-renault-trucks-kerax-heavy-rigid-recycling-body','eu-renault-trucks-kerax','eu','heavy-rigid','recycling-body',10,24,NULL,'none',136000,88,1.18),
('eu-renault-trucks-kerax-heavy-duty-tractor-none-45','eu-renault-trucks-kerax','eu','heavy-duty-tractor','none',45,NULL,45,'semi',185000,93,1.3),
('eu-scania-l-series-heavy-rigid-dry-box','eu-scania-l-series','eu','heavy-rigid','dry-box',10,55,NULL,'none',122000,89,1),
('eu-scania-l-series-heavy-rigid-refrigerated','eu-scania-l-series','eu','heavy-rigid','refrigerated',9,46,NULL,'none',147700,87,1.12),
('eu-scania-l-series-heavy-rigid-industrial-flatbed','eu-scania-l-series','eu','heavy-rigid','industrial-flatbed',12,35,NULL,'none',115600,90,1.05),
('eu-scania-l-series-heavy-rigid-construction-tipper','eu-scania-l-series','eu','heavy-rigid','construction-tipper',12,12,NULL,'none',129500,92,1.12),
('eu-scania-l-series-heavy-rigid-recycling-body','eu-scania-l-series','eu','heavy-rigid','recycling-body',10,24,NULL,'none',145500,90,1.18),
('eu-scania-p-series-heavy-rigid-dry-box','eu-scania-p-series','eu','heavy-rigid','dry-box',10,55,12,'drawbar',122000,89,1),
('eu-scania-p-series-heavy-rigid-refrigerated','eu-scania-p-series','eu','heavy-rigid','refrigerated',9,46,NULL,'none',147700,87,1.12),
('eu-scania-p-series-heavy-rigid-industrial-flatbed','eu-scania-p-series','eu','heavy-rigid','industrial-flatbed',12,35,NULL,'none',115600,90,1.05),
('eu-scania-p-series-heavy-rigid-construction-tipper','eu-scania-p-series','eu','heavy-rigid','construction-tipper',12,12,NULL,'none',129500,92,1.12),
('eu-scania-p-series-heavy-rigid-recycling-body','eu-scania-p-series','eu','heavy-rigid','recycling-body',10,24,NULL,'none',145500,90,1.18),
('eu-scania-p-series-standard-tractor-none-24','eu-scania-p-series','eu','standard-tractor','none',24,NULL,24,'semi',126300,89,1),
('eu-scania-g-series-heavy-rigid-dry-box','eu-scania-g-series','eu','heavy-rigid','dry-box',10,55,NULL,'none',122000,89,1),
('eu-scania-g-series-heavy-rigid-refrigerated','eu-scania-g-series','eu','heavy-rigid','refrigerated',9,46,NULL,'none',147700,87,1.12),
('eu-scania-g-series-heavy-rigid-industrial-flatbed','eu-scania-g-series','eu','heavy-rigid','industrial-flatbed',12,35,NULL,'none',115600,90,1.05),
('eu-scania-g-series-standard-tractor-none-24','eu-scania-g-series','eu','standard-tractor','none',24,NULL,24,'semi',126300,89,1),
('eu-scania-r-series-standard-tractor-none-24','eu-scania-r-series','eu','standard-tractor','none',24,NULL,24,'semi',126300,89,1),
('eu-scania-r-series-long-distance-tractor-none-26','eu-scania-r-series','eu','long-distance-tractor','none',26,NULL,26,'semi',155200,92,0.95),
('eu-scania-r-series-long-distance-tractor-none-24','eu-scania-r-series','eu','long-distance-tractor','none',24,NULL,24,'semi',163700,94,0.95),
('eu-scania-r-series-heavy-duty-tractor-none-45','eu-scania-r-series','eu','heavy-duty-tractor','none',45,NULL,45,'semi',198000,95,1.3),
('eu-scania-s-series-long-distance-tractor-none-26','eu-scania-s-series','eu','long-distance-tractor','none',26,NULL,26,'semi',155200,92,0.95),
('eu-scania-s-series-long-distance-tractor-none-24','eu-scania-s-series','eu','long-distance-tractor','none',24,NULL,24,'semi',163700,94,0.95),
('eu-scania-4-series-heavy-rigid-dry-box','eu-scania-4-series','eu','heavy-rigid','dry-box',10,55,NULL,'none',122000,89,1),
('eu-scania-4-series-heavy-rigid-refrigerated','eu-scania-4-series','eu','heavy-rigid','refrigerated',9,46,NULL,'none',147700,87,1.12),
('eu-scania-4-series-heavy-rigid-industrial-flatbed','eu-scania-4-series','eu','heavy-rigid','industrial-flatbed',12,35,NULL,'none',115600,90,1.05),
('eu-scania-4-series-standard-tractor-none-24','eu-scania-4-series','eu','standard-tractor','none',24,NULL,24,'semi',126300,89,1),
('eu-scania-4-series-long-distance-tractor-none-26','eu-scania-4-series','eu','long-distance-tractor','none',26,NULL,26,'semi',155200,92,0.95),
('eu-scania-4-series-long-distance-tractor-none-24','eu-scania-4-series','eu','long-distance-tractor','none',24,NULL,24,'semi',163700,94,0.95),
('eu-iveco-eurocargo-light-rigid-dry-box','eu-iveco-eurocargo','eu','light-rigid','dry-box',4,24,NULL,'none',52000,80,1),
('eu-iveco-eurocargo-light-rigid-refrigerated','eu-iveco-eurocargo','eu','light-rigid','refrigerated',3,18,NULL,'none',65000,79,1.15),
('eu-iveco-eurocargo-light-rigid-industrial-flatbed','eu-iveco-eurocargo','eu','light-rigid','industrial-flatbed',4,15,NULL,'none',48000,82,1),
('eu-iveco-eurocargo-medium-rigid-dry-box','eu-iveco-eurocargo','eu','medium-rigid','dry-box',6,40,NULL,'none',76000,83,1),
('eu-iveco-eurocargo-medium-rigid-refrigerated','eu-iveco-eurocargo','eu','medium-rigid','refrigerated',5,33,NULL,'none',93000,82,1.12),
('eu-iveco-eurocargo-medium-rigid-industrial-flatbed','eu-iveco-eurocargo','eu','medium-rigid','industrial-flatbed',6,25,NULL,'none',71000,85,1),
('eu-iveco-eurocargo-heavy-rigid-dry-box','eu-iveco-eurocargo','eu','heavy-rigid','dry-box',10,55,12,'drawbar',114000,87,1),
('eu-iveco-eurocargo-heavy-rigid-refrigerated','eu-iveco-eurocargo','eu','heavy-rigid','refrigerated',9,46,NULL,'none',138000,85,1.12),
('eu-iveco-eurocargo-heavy-rigid-industrial-flatbed','eu-iveco-eurocargo','eu','heavy-rigid','industrial-flatbed',12,35,NULL,'none',108000,88,1.05),
('eu-iveco-eurocargo-heavy-rigid-construction-tipper','eu-iveco-eurocargo','eu','heavy-rigid','construction-tipper',12,12,NULL,'none',121000,90,1.12),
('eu-iveco-eurocargo-heavy-rigid-recycling-body','eu-iveco-eurocargo','eu','heavy-rigid','recycling-body',10,24,NULL,'none',136000,88,1.18),
('eu-iveco-s-way-standard-tractor-none-24','eu-iveco-s-way','eu','standard-tractor','none',24,NULL,24,'semi',118000,87,1),
('eu-iveco-s-way-long-distance-tractor-none-26','eu-iveco-s-way','eu','long-distance-tractor','none',26,NULL,26,'semi',145000,90,0.95),
('eu-iveco-s-way-long-distance-tractor-none-24','eu-iveco-s-way','eu','long-distance-tractor','none',24,NULL,24,'semi',153000,92,0.95),
('eu-iveco-x-way-heavy-rigid-dry-box','eu-iveco-x-way','eu','heavy-rigid','dry-box',10,55,NULL,'none',114000,87,1),
('eu-iveco-x-way-heavy-rigid-refrigerated','eu-iveco-x-way','eu','heavy-rigid','refrigerated',9,46,NULL,'none',138000,85,1.12),
('eu-iveco-x-way-heavy-rigid-industrial-flatbed','eu-iveco-x-way','eu','heavy-rigid','industrial-flatbed',12,35,NULL,'none',108000,88,1.05),
('eu-iveco-x-way-heavy-rigid-construction-tipper','eu-iveco-x-way','eu','heavy-rigid','construction-tipper',12,12,NULL,'none',121000,90,1.12),
('eu-iveco-x-way-heavy-rigid-recycling-body','eu-iveco-x-way','eu','heavy-rigid','recycling-body',10,24,NULL,'none',136000,88,1.18),
('eu-iveco-x-way-standard-tractor-none-24','eu-iveco-x-way','eu','standard-tractor','none',24,NULL,24,'semi',118000,87,1),
('eu-iveco-x-way-heavy-duty-tractor-none-45','eu-iveco-x-way','eu','heavy-duty-tractor','none',45,NULL,45,'semi',185000,93,1.3),
('eu-iveco-t-way-heavy-rigid-dry-box','eu-iveco-t-way','eu','heavy-rigid','dry-box',10,55,NULL,'none',114000,87,1),
('eu-iveco-t-way-heavy-rigid-refrigerated','eu-iveco-t-way','eu','heavy-rigid','refrigerated',9,46,NULL,'none',138000,85,1.12),
('eu-iveco-t-way-heavy-rigid-industrial-flatbed','eu-iveco-t-way','eu','heavy-rigid','industrial-flatbed',12,35,NULL,'none',108000,88,1.05),
('eu-iveco-t-way-heavy-rigid-construction-tipper','eu-iveco-t-way','eu','heavy-rigid','construction-tipper',12,12,NULL,'none',121000,90,1.12),
('eu-iveco-t-way-heavy-rigid-recycling-body','eu-iveco-t-way','eu','heavy-rigid','recycling-body',10,24,NULL,'none',136000,88,1.18),
('eu-iveco-t-way-heavy-duty-tractor-none-45','eu-iveco-t-way','eu','heavy-duty-tractor','none',45,NULL,45,'semi',185000,93,1.3),
('eu-iveco-stralis-standard-tractor-none-24','eu-iveco-stralis','eu','standard-tractor','none',24,NULL,24,'semi',118000,87,1),
('eu-iveco-stralis-long-distance-tractor-none-26','eu-iveco-stralis','eu','long-distance-tractor','none',26,NULL,26,'semi',145000,90,0.95),
('eu-iveco-stralis-long-distance-tractor-none-24','eu-iveco-stralis','eu','long-distance-tractor','none',24,NULL,24,'semi',153000,92,0.95),
('eu-iveco-trakker-heavy-rigid-dry-box','eu-iveco-trakker','eu','heavy-rigid','dry-box',10,55,NULL,'none',114000,87,1),
('eu-iveco-trakker-heavy-rigid-refrigerated','eu-iveco-trakker','eu','heavy-rigid','refrigerated',9,46,NULL,'none',138000,85,1.12),
('eu-iveco-trakker-heavy-rigid-industrial-flatbed','eu-iveco-trakker','eu','heavy-rigid','industrial-flatbed',12,35,NULL,'none',108000,88,1.05),
('eu-iveco-trakker-heavy-rigid-construction-tipper','eu-iveco-trakker','eu','heavy-rigid','construction-tipper',12,12,NULL,'none',121000,90,1.12),
('eu-iveco-trakker-heavy-rigid-recycling-body','eu-iveco-trakker','eu','heavy-rigid','recycling-body',10,24,NULL,'none',136000,88,1.18),
('eu-iveco-trakker-heavy-duty-tractor-none-45','eu-iveco-trakker','eu','heavy-duty-tractor','none',45,NULL,45,'semi',185000,93,1.3),
('eu-fuso-canter-7c15-light-rigid-dry-box','eu-fuso-canter-7c15','eu','light-rigid','dry-box',3,20,NULL,'none',45000,78,1.05),
('eu-fuso-canter-7c15-light-rigid-industrial-flatbed','eu-fuso-canter-7c15','eu','light-rigid','industrial-flatbed',3,12,NULL,'none',42000,80,1.05),
('eu-fuso-canter-7c18-light-rigid-dry-box','eu-fuso-canter-7c18','eu','light-rigid','dry-box',3,20,NULL,'none',45000,78,1.05),
('eu-fuso-canter-7c18-light-rigid-industrial-flatbed','eu-fuso-canter-7c18','eu','light-rigid','industrial-flatbed',3,12,NULL,'none',42000,80,1.05),
('na-isuzu-nqr-light-rigid-dry-box','na-isuzu-nqr','na','light-rigid','dry-box',3,20,NULL,'none',49100,78,1.05),
('na-isuzu-nqr-light-rigid-industrial-flatbed','na-isuzu-nqr','na','light-rigid','industrial-flatbed',3,12,NULL,'none',45800,80,1.05),
('na-isuzu-nrr-light-rigid-dry-box','na-isuzu-nrr','na','light-rigid','dry-box',4,24,NULL,'none',56700,80,1),
('na-isuzu-nrr-light-rigid-refrigerated','na-isuzu-nrr','na','light-rigid','refrigerated',3,18,NULL,'none',70900,79,1.15),
('na-isuzu-nrr-light-rigid-industrial-flatbed','na-isuzu-nrr','na','light-rigid','industrial-flatbed',4,15,NULL,'none',52300,82,1),
('na-isuzu-ftr-medium-rigid-dry-box','na-isuzu-ftr','na','medium-rigid','dry-box',6,40,NULL,'none',82800,83,1),
('na-isuzu-ftr-medium-rigid-refrigerated','na-isuzu-ftr','na','medium-rigid','refrigerated',5,33,NULL,'none',101400,82,1.12),
('na-isuzu-ftr-medium-rigid-industrial-flatbed','na-isuzu-ftr','na','medium-rigid','industrial-flatbed',6,25,NULL,'none',77400,85,1),
('na-isuzu-fvr-medium-rigid-dry-box','na-isuzu-fvr','na','medium-rigid','dry-box',6,40,NULL,'none',82800,83,1),
('na-isuzu-fvr-medium-rigid-refrigerated','na-isuzu-fvr','na','medium-rigid','refrigerated',5,33,NULL,'none',101400,82,1.12),
('na-isuzu-fvr-medium-rigid-industrial-flatbed','na-isuzu-fvr','na','medium-rigid','industrial-flatbed',6,25,NULL,'none',77400,85,1),
('na-ford-f-550-chassis-cab-light-rigid-dry-box','na-ford-f-550-chassis-cab','na','light-rigid','dry-box',3,20,NULL,'none',49100,78,1.05),
('na-ford-f-550-chassis-cab-light-rigid-industrial-flatbed','na-ford-f-550-chassis-cab','na','light-rigid','industrial-flatbed',3,12,NULL,'none',45800,80,1.05),
('na-ford-f-600-chassis-cab-light-rigid-dry-box','na-ford-f-600-chassis-cab','na','light-rigid','dry-box',4,24,NULL,'none',56700,80,1),
('na-ford-f-600-chassis-cab-light-rigid-refrigerated','na-ford-f-600-chassis-cab','na','light-rigid','refrigerated',3,18,NULL,'none',70900,79,1.15),
('na-ford-f-600-chassis-cab-light-rigid-industrial-flatbed','na-ford-f-600-chassis-cab','na','light-rigid','industrial-flatbed',4,15,NULL,'none',52300,82,1),
('na-ford-f-650-light-rigid-dry-box','na-ford-f-650','na','light-rigid','dry-box',4,24,NULL,'none',56700,80,1),
('na-ford-f-650-light-rigid-refrigerated','na-ford-f-650','na','light-rigid','refrigerated',3,18,NULL,'none',70900,79,1.15),
('na-ford-f-650-light-rigid-industrial-flatbed','na-ford-f-650','na','light-rigid','industrial-flatbed',4,15,NULL,'none',52300,82,1),
('na-ford-f-650-medium-rigid-dry-box','na-ford-f-650','na','medium-rigid','dry-box',6,40,NULL,'none',82800,83,1),
('na-ford-f-650-medium-rigid-refrigerated','na-ford-f-650','na','medium-rigid','refrigerated',5,33,NULL,'none',101400,82,1.12),
('na-ford-f-650-medium-rigid-industrial-flatbed','na-ford-f-650','na','medium-rigid','industrial-flatbed',6,25,NULL,'none',77400,85,1),
('na-ford-f-750-medium-rigid-dry-box','na-ford-f-750','na','medium-rigid','dry-box',6,40,NULL,'none',82800,83,1),
('na-ford-f-750-medium-rigid-refrigerated','na-ford-f-750','na','medium-rigid','refrigerated',5,33,NULL,'none',101400,82,1.12),
('na-ford-f-750-medium-rigid-industrial-flatbed','na-ford-f-750','na','medium-rigid','industrial-flatbed',6,25,NULL,'none',77400,85,1),
('na-freightliner-m2-106-plus-medium-rigid-dry-box','na-freightliner-m2-106-plus','na','medium-rigid','dry-box',6,40,NULL,'none',82800,83,1),
('na-freightliner-m2-106-plus-medium-rigid-refrigerated','na-freightliner-m2-106-plus','na','medium-rigid','refrigerated',5,33,NULL,'none',101400,82,1.12),
('na-freightliner-m2-106-plus-medium-rigid-industrial-flatbed','na-freightliner-m2-106-plus','na','medium-rigid','industrial-flatbed',6,25,NULL,'none',77400,85,1),
('na-freightliner-m2-106-plus-heavy-rigid-dry-box','na-freightliner-m2-106-plus','na','heavy-rigid','dry-box',10,55,NULL,'none',124300,87,1),
('na-freightliner-m2-106-plus-heavy-rigid-refrigerated','na-freightliner-m2-106-plus','na','heavy-rigid','refrigerated',9,46,NULL,'none',150400,85,1.12),
('na-freightliner-m2-106-plus-heavy-rigid-industrial-flatbed','na-freightliner-m2-106-plus','na','heavy-rigid','industrial-flatbed',12,35,NULL,'none',117700,88,1.05),
('na-freightliner-m2-106-plus-heavy-rigid-construction-tipper','na-freightliner-m2-106-plus','na','heavy-rigid','construction-tipper',12,12,NULL,'none',131900,90,1.12),
('na-freightliner-m2-106-plus-heavy-rigid-recycling-body','na-freightliner-m2-106-plus','na','heavy-rigid','recycling-body',10,24,NULL,'none',148200,88,1.18),
('na-freightliner-m2-112-plus-heavy-rigid-dry-box','na-freightliner-m2-112-plus','na','heavy-rigid','dry-box',10,55,NULL,'none',124300,87,1),
('na-freightliner-m2-112-plus-heavy-rigid-refrigerated','na-freightliner-m2-112-plus','na','heavy-rigid','refrigerated',9,46,NULL,'none',150400,85,1.12),
('na-freightliner-m2-112-plus-heavy-rigid-industrial-flatbed','na-freightliner-m2-112-plus','na','heavy-rigid','industrial-flatbed',12,35,NULL,'none',117700,88,1.05),
('na-freightliner-m2-112-plus-heavy-rigid-construction-tipper','na-freightliner-m2-112-plus','na','heavy-rigid','construction-tipper',12,12,NULL,'none',131900,90,1.12),
('na-freightliner-m2-112-plus-heavy-rigid-recycling-body','na-freightliner-m2-112-plus','na','heavy-rigid','recycling-body',10,24,NULL,'none',148200,88,1.18),
('na-freightliner-m2-112-plus-standard-tractor-none-24','na-freightliner-m2-112-plus','na','standard-tractor','none',24,NULL,24,'semi',128600,87,1),
('na-freightliner-108sd-plus-heavy-rigid-dry-box','na-freightliner-108sd-plus','na','heavy-rigid','dry-box',10,55,NULL,'none',124300,87,1),
('na-freightliner-108sd-plus-heavy-rigid-refrigerated','na-freightliner-108sd-plus','na','heavy-rigid','refrigerated',9,46,NULL,'none',150400,85,1.12),
('na-freightliner-108sd-plus-heavy-rigid-industrial-flatbed','na-freightliner-108sd-plus','na','heavy-rigid','industrial-flatbed',12,35,NULL,'none',117700,88,1.05),
('na-freightliner-108sd-plus-heavy-rigid-construction-tipper','na-freightliner-108sd-plus','na','heavy-rigid','construction-tipper',12,12,NULL,'none',131900,90,1.12),
('na-freightliner-108sd-plus-heavy-rigid-recycling-body','na-freightliner-108sd-plus','na','heavy-rigid','recycling-body',10,24,NULL,'none',148200,88,1.18),
('na-freightliner-114sd-plus-heavy-rigid-dry-box','na-freightliner-114sd-plus','na','heavy-rigid','dry-box',10,55,NULL,'none',124300,87,1),
('na-freightliner-114sd-plus-heavy-rigid-refrigerated','na-freightliner-114sd-plus','na','heavy-rigid','refrigerated',9,46,NULL,'none',150400,85,1.12),
('na-freightliner-114sd-plus-heavy-rigid-industrial-flatbed','na-freightliner-114sd-plus','na','heavy-rigid','industrial-flatbed',12,35,NULL,'none',117700,88,1.05),
('na-freightliner-114sd-plus-heavy-rigid-construction-tipper','na-freightliner-114sd-plus','na','heavy-rigid','construction-tipper',12,12,NULL,'none',131900,90,1.12),
('na-freightliner-114sd-plus-heavy-rigid-recycling-body','na-freightliner-114sd-plus','na','heavy-rigid','recycling-body',10,24,NULL,'none',148200,88,1.18),
('na-freightliner-114sd-plus-heavy-duty-tractor-none-45','na-freightliner-114sd-plus','na','heavy-duty-tractor','none',45,NULL,45,'semi',201700,93,1.3),
('na-freightliner-114sd-plus-heavy-duty-tractor-none-60','na-freightliner-114sd-plus','na','heavy-duty-tractor','none',60,NULL,60,'semi',250700,95,1.48),
('na-freightliner-cascadia-standard-tractor-none-24','na-freightliner-cascadia','na','standard-tractor','none',24,NULL,24,'semi',128600,87,1),
('na-freightliner-cascadia-long-distance-tractor-none-26','na-freightliner-cascadia','na','long-distance-tractor','none',26,NULL,26,'semi',158100,90,0.95),
('na-freightliner-cascadia-long-distance-tractor-none-24','na-freightliner-cascadia','na','long-distance-tractor','none',24,NULL,24,'semi',166800,92,0.95),
('na-freightliner-m2-106-pre-plus-medium-rigid-dry-box','na-freightliner-m2-106-pre-plus','na','medium-rigid','dry-box',6,40,NULL,'none',82800,83,1),
('na-freightliner-m2-106-pre-plus-medium-rigid-refrigerated','na-freightliner-m2-106-pre-plus','na','medium-rigid','refrigerated',5,33,NULL,'none',101400,82,1.12),
('na-freightliner-m2-106-pre-plus-medium-rigid-industrial-flatbed','na-freightliner-m2-106-pre-plus','na','medium-rigid','industrial-flatbed',6,25,NULL,'none',77400,85,1),
('na-freightliner-m2-106-pre-plus-heavy-rigid-dry-box','na-freightliner-m2-106-pre-plus','na','heavy-rigid','dry-box',10,55,NULL,'none',124300,87,1),
('na-freightliner-m2-106-pre-plus-heavy-rigid-refrigerated','na-freightliner-m2-106-pre-plus','na','heavy-rigid','refrigerated',9,46,NULL,'none',150400,85,1.12),
('na-freightliner-m2-106-pre-plus-heavy-rigid-industrial-flatbed','na-freightliner-m2-106-pre-plus','na','heavy-rigid','industrial-flatbed',12,35,NULL,'none',117700,88,1.05),
('na-freightliner-m2-106-pre-plus-heavy-rigid-construction-tipper','na-freightliner-m2-106-pre-plus','na','heavy-rigid','construction-tipper',12,12,NULL,'none',131900,90,1.12),
('na-freightliner-m2-106-pre-plus-heavy-rigid-recycling-body','na-freightliner-m2-106-pre-plus','na','heavy-rigid','recycling-body',10,24,NULL,'none',148200,88,1.18),
('na-freightliner-m2-112-pre-plus-heavy-rigid-dry-box','na-freightliner-m2-112-pre-plus','na','heavy-rigid','dry-box',10,55,NULL,'none',124300,87,1),
('na-freightliner-m2-112-pre-plus-heavy-rigid-refrigerated','na-freightliner-m2-112-pre-plus','na','heavy-rigid','refrigerated',9,46,NULL,'none',150400,85,1.12),
('na-freightliner-m2-112-pre-plus-heavy-rigid-industrial-flatbed','na-freightliner-m2-112-pre-plus','na','heavy-rigid','industrial-flatbed',12,35,NULL,'none',117700,88,1.05),
('na-freightliner-m2-112-pre-plus-standard-tractor-none-24','na-freightliner-m2-112-pre-plus','na','standard-tractor','none',24,NULL,24,'semi',128600,87,1),
('na-kenworth-t180-light-rigid-dry-box','na-kenworth-t180','na','light-rigid','dry-box',3,20,NULL,'none',52500,80,1.05),
('na-kenworth-t180-light-rigid-industrial-flatbed','na-kenworth-t180','na','light-rigid','industrial-flatbed',3,12,NULL,'none',49000,82,1.05),
('na-kenworth-t280-light-rigid-dry-box','na-kenworth-t280','na','light-rigid','dry-box',4,24,NULL,'none',60600,82,1),
('na-kenworth-t280-light-rigid-refrigerated','na-kenworth-t280','na','light-rigid','refrigerated',3,18,NULL,'none',75800,81,1.15),
('na-kenworth-t280-light-rigid-industrial-flatbed','na-kenworth-t280','na','light-rigid','industrial-flatbed',4,15,NULL,'none',56000,84,1),
('na-kenworth-t280-medium-rigid-dry-box','na-kenworth-t280','na','medium-rigid','dry-box',6,40,NULL,'none',88600,85,1),
('na-kenworth-t280-medium-rigid-refrigerated','na-kenworth-t280','na','medium-rigid','refrigerated',5,33,NULL,'none',108500,84,1.12),
('na-kenworth-t280-medium-rigid-industrial-flatbed','na-kenworth-t280','na','medium-rigid','industrial-flatbed',6,25,NULL,'none',82800,87,1),
('na-kenworth-t380-medium-rigid-dry-box','na-kenworth-t380','na','medium-rigid','dry-box',6,40,NULL,'none',88600,85,1),
('na-kenworth-t380-medium-rigid-refrigerated','na-kenworth-t380','na','medium-rigid','refrigerated',5,33,NULL,'none',108500,84,1.12),
('na-kenworth-t380-medium-rigid-industrial-flatbed','na-kenworth-t380','na','medium-rigid','industrial-flatbed',6,25,NULL,'none',82800,87,1),
('na-kenworth-t480-heavy-rigid-dry-box','na-kenworth-t480','na','heavy-rigid','dry-box',10,55,NULL,'none',133000,89,1),
('na-kenworth-t480-heavy-rigid-refrigerated','na-kenworth-t480','na','heavy-rigid','refrigerated',9,46,NULL,'none',160900,87,1.12),
('na-kenworth-t480-heavy-rigid-industrial-flatbed','na-kenworth-t480','na','heavy-rigid','industrial-flatbed',12,35,NULL,'none',126000,90,1.05),
('na-kenworth-t480-heavy-rigid-construction-tipper','na-kenworth-t480','na','heavy-rigid','construction-tipper',12,12,NULL,'none',141100,92,1.12),
('na-kenworth-t480-heavy-rigid-recycling-body','na-kenworth-t480','na','heavy-rigid','recycling-body',10,24,NULL,'none',158600,90,1.18),
('na-kenworth-t680-standard-tractor-none-24','na-kenworth-t680','na','standard-tractor','none',24,NULL,24,'semi',137600,89,1),
('na-kenworth-t680-long-distance-tractor-none-26','na-kenworth-t680','na','long-distance-tractor','none',26,NULL,26,'semi',169100,92,0.95),
('na-kenworth-t680-long-distance-tractor-none-24','na-kenworth-t680','na','long-distance-tractor','none',24,NULL,24,'semi',178400,94,0.95),
('na-kenworth-t880-heavy-rigid-dry-box','na-kenworth-t880','na','heavy-rigid','dry-box',10,55,NULL,'none',133000,89,1),
('na-kenworth-t880-heavy-rigid-refrigerated','na-kenworth-t880','na','heavy-rigid','refrigerated',9,46,NULL,'none',160900,87,1.12),
('na-kenworth-t880-heavy-rigid-industrial-flatbed','na-kenworth-t880','na','heavy-rigid','industrial-flatbed',12,35,NULL,'none',126000,90,1.05),
('na-kenworth-t880-heavy-rigid-construction-tipper','na-kenworth-t880','na','heavy-rigid','construction-tipper',12,12,NULL,'none',141100,92,1.12),
('na-kenworth-t880-heavy-rigid-recycling-body','na-kenworth-t880','na','heavy-rigid','recycling-body',10,24,NULL,'none',158600,90,1.18),
('na-kenworth-t880-heavy-duty-tractor-none-45','na-kenworth-t880','na','heavy-duty-tractor','none',45,NULL,45,'semi',215800,95,1.3),
('na-kenworth-t880-heavy-duty-tractor-none-60','na-kenworth-t880','na','heavy-duty-tractor','none',60,NULL,60,'semi',268200,97,1.48),
('na-kenworth-w990-long-distance-tractor-none-26','na-kenworth-w990','na','long-distance-tractor','none',26,NULL,26,'semi',169100,92,0.95),
('na-kenworth-w990-long-distance-tractor-none-24','na-kenworth-w990','na','long-distance-tractor','none',24,NULL,24,'semi',178400,94,0.95),
('na-kenworth-t660-standard-tractor-none-24','na-kenworth-t660','na','standard-tractor','none',24,NULL,24,'semi',137600,89,1),
('na-kenworth-t660-long-distance-tractor-none-26','na-kenworth-t660','na','long-distance-tractor','none',26,NULL,26,'semi',169100,92,0.95),
('na-kenworth-t660-long-distance-tractor-none-24','na-kenworth-t660','na','long-distance-tractor','none',24,NULL,24,'semi',178400,94,0.95),
('na-peterbilt-535-light-rigid-dry-box','na-peterbilt-535','na','light-rigid','dry-box',3,20,NULL,'none',52500,80,1.05),
('na-peterbilt-535-light-rigid-industrial-flatbed','na-peterbilt-535','na','light-rigid','industrial-flatbed',3,12,NULL,'none',49000,82,1.05),
('na-peterbilt-536-light-rigid-dry-box','na-peterbilt-536','na','light-rigid','dry-box',4,24,NULL,'none',60600,82,1),
('na-peterbilt-536-light-rigid-refrigerated','na-peterbilt-536','na','light-rigid','refrigerated',3,18,NULL,'none',75800,81,1.15),
('na-peterbilt-536-light-rigid-industrial-flatbed','na-peterbilt-536','na','light-rigid','industrial-flatbed',4,15,NULL,'none',56000,84,1),
('na-peterbilt-536-medium-rigid-dry-box','na-peterbilt-536','na','medium-rigid','dry-box',6,40,NULL,'none',88600,85,1),
('na-peterbilt-536-medium-rigid-refrigerated','na-peterbilt-536','na','medium-rigid','refrigerated',5,33,NULL,'none',108500,84,1.12),
('na-peterbilt-536-medium-rigid-industrial-flatbed','na-peterbilt-536','na','medium-rigid','industrial-flatbed',6,25,NULL,'none',82800,87,1),
('na-peterbilt-537-medium-rigid-dry-box','na-peterbilt-537','na','medium-rigid','dry-box',6,40,NULL,'none',88600,85,1),
('na-peterbilt-537-medium-rigid-refrigerated','na-peterbilt-537','na','medium-rigid','refrigerated',5,33,NULL,'none',108500,84,1.12),
('na-peterbilt-537-medium-rigid-industrial-flatbed','na-peterbilt-537','na','medium-rigid','industrial-flatbed',6,25,NULL,'none',82800,87,1),
('na-peterbilt-548-heavy-rigid-dry-box','na-peterbilt-548','na','heavy-rigid','dry-box',10,55,NULL,'none',133000,89,1),
('na-peterbilt-548-heavy-rigid-refrigerated','na-peterbilt-548','na','heavy-rigid','refrigerated',9,46,NULL,'none',160900,87,1.12),
('na-peterbilt-548-heavy-rigid-industrial-flatbed','na-peterbilt-548','na','heavy-rigid','industrial-flatbed',12,35,NULL,'none',126000,90,1.05),
('na-peterbilt-548-heavy-rigid-construction-tipper','na-peterbilt-548','na','heavy-rigid','construction-tipper',12,12,NULL,'none',141100,92,1.12),
('na-peterbilt-548-heavy-rigid-recycling-body','na-peterbilt-548','na','heavy-rigid','recycling-body',10,24,NULL,'none',158600,90,1.18),
('na-peterbilt-579-standard-tractor-none-24','na-peterbilt-579','na','standard-tractor','none',24,NULL,24,'semi',137600,89,1),
('na-peterbilt-579-long-distance-tractor-none-26','na-peterbilt-579','na','long-distance-tractor','none',26,NULL,26,'semi',169100,92,0.95),
('na-peterbilt-579-long-distance-tractor-none-24','na-peterbilt-579','na','long-distance-tractor','none',24,NULL,24,'semi',178400,94,0.95),
('na-peterbilt-567-heavy-rigid-dry-box','na-peterbilt-567','na','heavy-rigid','dry-box',10,55,NULL,'none',133000,89,1),
('na-peterbilt-567-heavy-rigid-refrigerated','na-peterbilt-567','na','heavy-rigid','refrigerated',9,46,NULL,'none',160900,87,1.12),
('na-peterbilt-567-heavy-rigid-industrial-flatbed','na-peterbilt-567','na','heavy-rigid','industrial-flatbed',12,35,NULL,'none',126000,90,1.05),
('na-peterbilt-567-heavy-rigid-construction-tipper','na-peterbilt-567','na','heavy-rigid','construction-tipper',12,12,NULL,'none',141100,92,1.12),
('na-peterbilt-567-heavy-rigid-recycling-body','na-peterbilt-567','na','heavy-rigid','recycling-body',10,24,NULL,'none',158600,90,1.18),
('na-peterbilt-567-heavy-duty-tractor-none-45','na-peterbilt-567','na','heavy-duty-tractor','none',45,NULL,45,'semi',215800,95,1.3),
('na-peterbilt-589-long-distance-tractor-none-26','na-peterbilt-589','na','long-distance-tractor','none',26,NULL,26,'semi',169100,92,0.95),
('na-peterbilt-589-long-distance-tractor-none-24','na-peterbilt-589','na','long-distance-tractor','none',24,NULL,24,'semi',178400,94,0.95),
('na-peterbilt-389-standard-tractor-none-24','na-peterbilt-389','na','standard-tractor','none',24,NULL,24,'semi',137600,89,1),
('na-peterbilt-389-long-distance-tractor-none-26','na-peterbilt-389','na','long-distance-tractor','none',26,NULL,26,'semi',169100,92,0.95),
('na-peterbilt-389-long-distance-tractor-none-24','na-peterbilt-389','na','long-distance-tractor','none',24,NULL,24,'semi',178400,94,0.95),
('na-peterbilt-379-standard-tractor-none-24','na-peterbilt-379','na','standard-tractor','none',24,NULL,24,'semi',137600,89,1),
('na-peterbilt-379-long-distance-tractor-none-26','na-peterbilt-379','na','long-distance-tractor','none',26,NULL,26,'semi',169100,92,0.95),
('na-peterbilt-379-long-distance-tractor-none-24','na-peterbilt-379','na','long-distance-tractor','none',24,NULL,24,'semi',178400,94,0.95),
('na-international-cv-light-rigid-dry-box','na-international-cv','na','light-rigid','dry-box',3,20,NULL,'none',49100,78,1.05),
('na-international-cv-light-rigid-industrial-flatbed','na-international-cv','na','light-rigid','industrial-flatbed',3,12,NULL,'none',45800,80,1.05),
('na-international-mv-medium-rigid-dry-box','na-international-mv','na','medium-rigid','dry-box',6,40,NULL,'none',82800,83,1),
('na-international-mv-medium-rigid-refrigerated','na-international-mv','na','medium-rigid','refrigerated',5,33,NULL,'none',101400,82,1.12),
('na-international-mv-medium-rigid-industrial-flatbed','na-international-mv','na','medium-rigid','industrial-flatbed',6,25,NULL,'none',77400,85,1),
('na-international-hv-heavy-rigid-dry-box','na-international-hv','na','heavy-rigid','dry-box',10,55,NULL,'none',124300,87,1),
('na-international-hv-heavy-rigid-refrigerated','na-international-hv','na','heavy-rigid','refrigerated',9,46,NULL,'none',150400,85,1.12),
('na-international-hv-heavy-rigid-industrial-flatbed','na-international-hv','na','heavy-rigid','industrial-flatbed',12,35,NULL,'none',117700,88,1.05),
('na-international-hv-heavy-rigid-construction-tipper','na-international-hv','na','heavy-rigid','construction-tipper',12,12,NULL,'none',131900,90,1.12),
('na-international-hv-heavy-rigid-recycling-body','na-international-hv','na','heavy-rigid','recycling-body',10,24,NULL,'none',148200,88,1.18),
('na-international-lt-standard-tractor-none-24','na-international-lt','na','standard-tractor','none',24,NULL,24,'semi',128600,87,1),
('na-international-lt-long-distance-tractor-none-26','na-international-lt','na','long-distance-tractor','none',26,NULL,26,'semi',158100,90,0.95),
('na-international-lt-long-distance-tractor-none-24','na-international-lt','na','long-distance-tractor','none',24,NULL,24,'semi',166800,92,0.95),
('na-international-rh-standard-tractor-none-24','na-international-rh','na','standard-tractor','none',24,NULL,24,'semi',128600,87,1),
('na-international-hx-heavy-rigid-dry-box','na-international-hx','na','heavy-rigid','dry-box',10,55,NULL,'none',124300,87,1),
('na-international-hx-heavy-rigid-refrigerated','na-international-hx','na','heavy-rigid','refrigerated',9,46,NULL,'none',150400,85,1.12),
('na-international-hx-heavy-rigid-industrial-flatbed','na-international-hx','na','heavy-rigid','industrial-flatbed',12,35,NULL,'none',117700,88,1.05),
('na-international-hx-heavy-rigid-construction-tipper','na-international-hx','na','heavy-rigid','construction-tipper',12,12,NULL,'none',131900,90,1.12),
('na-international-hx-heavy-rigid-recycling-body','na-international-hx','na','heavy-rigid','recycling-body',10,24,NULL,'none',148200,88,1.18),
('na-international-hx-heavy-duty-tractor-none-45','na-international-hx','na','heavy-duty-tractor','none',45,NULL,45,'semi',201700,93,1.3),
('na-international-hx-heavy-duty-tractor-none-60','na-international-hx','na','heavy-duty-tractor','none',60,NULL,60,'semi',250700,95,1.48),
('na-international-durastar-medium-rigid-dry-box','na-international-durastar','na','medium-rigid','dry-box',6,40,NULL,'none',82800,83,1),
('na-international-durastar-medium-rigid-refrigerated','na-international-durastar','na','medium-rigid','refrigerated',5,33,NULL,'none',101400,82,1.12),
('na-international-durastar-medium-rigid-industrial-flatbed','na-international-durastar','na','medium-rigid','industrial-flatbed',6,25,NULL,'none',77400,85,1),
('na-international-prostar-standard-tractor-none-24','na-international-prostar','na','standard-tractor','none',24,NULL,24,'semi',128600,87,1),
('na-international-prostar-long-distance-tractor-none-26','na-international-prostar','na','long-distance-tractor','none',26,NULL,26,'semi',158100,90,0.95),
('na-international-prostar-long-distance-tractor-none-24','na-international-prostar','na','long-distance-tractor','none',24,NULL,24,'semi',166800,92,0.95),
('na-international-workstar-heavy-rigid-dry-box','na-international-workstar','na','heavy-rigid','dry-box',10,55,NULL,'none',124300,87,1),
('na-international-workstar-heavy-rigid-refrigerated','na-international-workstar','na','heavy-rigid','refrigerated',9,46,NULL,'none',150400,85,1.12),
('na-international-workstar-heavy-rigid-industrial-flatbed','na-international-workstar','na','heavy-rigid','industrial-flatbed',12,35,NULL,'none',117700,88,1.05),
('na-international-workstar-heavy-rigid-construction-tipper','na-international-workstar','na','heavy-rigid','construction-tipper',12,12,NULL,'none',131900,90,1.12),
('na-international-workstar-heavy-rigid-recycling-body','na-international-workstar','na','heavy-rigid','recycling-body',10,24,NULL,'none',148200,88,1.18),
('na-international-workstar-heavy-duty-tractor-none-45','na-international-workstar','na','heavy-duty-tractor','none',45,NULL,45,'semi',201700,93,1.3),
('na-mack-md-medium-rigid-dry-box','na-mack-md','na','medium-rigid','dry-box',6,40,NULL,'none',82800,83,1),
('na-mack-md-medium-rigid-refrigerated','na-mack-md','na','medium-rigid','refrigerated',5,33,NULL,'none',101400,82,1.12),
('na-mack-md-medium-rigid-industrial-flatbed','na-mack-md','na','medium-rigid','industrial-flatbed',6,25,NULL,'none',77400,85,1),
('na-mack-granite-heavy-rigid-dry-box','na-mack-granite','na','heavy-rigid','dry-box',10,55,NULL,'none',124300,87,1),
('na-mack-granite-heavy-rigid-refrigerated','na-mack-granite','na','heavy-rigid','refrigerated',9,46,NULL,'none',150400,85,1.12),
('na-mack-granite-heavy-rigid-industrial-flatbed','na-mack-granite','na','heavy-rigid','industrial-flatbed',12,35,NULL,'none',117700,88,1.05),
('na-mack-granite-heavy-rigid-construction-tipper','na-mack-granite','na','heavy-rigid','construction-tipper',12,12,NULL,'none',131900,90,1.12),
('na-mack-granite-heavy-rigid-recycling-body','na-mack-granite','na','heavy-rigid','recycling-body',10,24,NULL,'none',148200,88,1.18),
('na-mack-granite-heavy-duty-tractor-none-45','na-mack-granite','na','heavy-duty-tractor','none',45,NULL,45,'semi',201700,93,1.3),
('na-mack-granite-heavy-duty-tractor-none-60','na-mack-granite','na','heavy-duty-tractor','none',60,NULL,60,'semi',250700,95,1.48),
('na-mack-anthem-standard-tractor-none-24','na-mack-anthem','na','standard-tractor','none',24,NULL,24,'semi',128600,87,1),
('na-mack-anthem-long-distance-tractor-none-26','na-mack-anthem','na','long-distance-tractor','none',26,NULL,26,'semi',158100,90,0.95),
('na-mack-anthem-long-distance-tractor-none-24','na-mack-anthem','na','long-distance-tractor','none',24,NULL,24,'semi',166800,92,0.95),
('na-mack-pinnacle-standard-tractor-none-24','na-mack-pinnacle','na','standard-tractor','none',24,NULL,24,'semi',128600,87,1),
('na-mack-pinnacle-long-distance-tractor-none-26','na-mack-pinnacle','na','long-distance-tractor','none',26,NULL,26,'semi',158100,90,0.95),
('na-mack-pinnacle-long-distance-tractor-none-24','na-mack-pinnacle','na','long-distance-tractor','none',24,NULL,24,'semi',166800,92,0.95),
('na-mack-pioneer-long-distance-tractor-none-26','na-mack-pioneer','na','long-distance-tractor','none',26,NULL,26,'semi',158100,90,0.95),
('na-mack-pioneer-long-distance-tractor-none-24','na-mack-pioneer','na','long-distance-tractor','none',24,NULL,24,'semi',166800,92,0.95),
('na-volvo-vnl-standard-tractor-none-24','na-volvo-vnl','na','standard-tractor','none',24,NULL,24,'semi',137600,89,1),
('na-volvo-vnl-long-distance-tractor-none-26','na-volvo-vnl','na','long-distance-tractor','none',26,NULL,26,'semi',169100,92,0.95),
('na-volvo-vnl-long-distance-tractor-none-24','na-volvo-vnl','na','long-distance-tractor','none',24,NULL,24,'semi',178400,94,0.95),
('na-volvo-vnr-standard-tractor-none-24','na-volvo-vnr','na','standard-tractor','none',24,NULL,24,'semi',137600,89,1),
('na-volvo-vnr-long-distance-tractor-none-26','na-volvo-vnr','na','long-distance-tractor','none',26,NULL,26,'semi',169100,92,0.95),
('na-volvo-vnr-long-distance-tractor-none-24','na-volvo-vnr','na','long-distance-tractor','none',24,NULL,24,'semi',178400,94,0.95),
('na-volvo-vhd-heavy-rigid-dry-box','na-volvo-vhd','na','heavy-rigid','dry-box',10,55,NULL,'none',133000,89,1),
('na-volvo-vhd-heavy-rigid-refrigerated','na-volvo-vhd','na','heavy-rigid','refrigerated',9,46,NULL,'none',160900,87,1.12),
('na-volvo-vhd-heavy-rigid-industrial-flatbed','na-volvo-vhd','na','heavy-rigid','industrial-flatbed',12,35,NULL,'none',126000,90,1.05),
('na-volvo-vhd-heavy-rigid-construction-tipper','na-volvo-vhd','na','heavy-rigid','construction-tipper',12,12,NULL,'none',141100,92,1.12),
('na-volvo-vhd-heavy-rigid-recycling-body','na-volvo-vhd','na','heavy-rigid','recycling-body',10,24,NULL,'none',158600,90,1.18),
('na-volvo-vhd-heavy-duty-tractor-none-45','na-volvo-vhd','na','heavy-duty-tractor','none',45,NULL,45,'semi',215800,95,1.3),
('na-western-star-47x-heavy-rigid-dry-box','na-western-star-47x','na','heavy-rigid','dry-box',10,55,NULL,'none',124300,87,1),
('na-western-star-47x-heavy-rigid-refrigerated','na-western-star-47x','na','heavy-rigid','refrigerated',9,46,NULL,'none',150400,85,1.12),
('na-western-star-47x-heavy-rigid-industrial-flatbed','na-western-star-47x','na','heavy-rigid','industrial-flatbed',12,35,NULL,'none',117700,88,1.05),
('na-western-star-47x-heavy-rigid-construction-tipper','na-western-star-47x','na','heavy-rigid','construction-tipper',12,12,NULL,'none',131900,90,1.12),
('na-western-star-47x-heavy-rigid-recycling-body','na-western-star-47x','na','heavy-rigid','recycling-body',10,24,NULL,'none',148200,88,1.18),
('na-western-star-49x-heavy-rigid-dry-box','na-western-star-49x','na','heavy-rigid','dry-box',10,55,NULL,'none',124300,87,1),
('na-western-star-49x-heavy-rigid-refrigerated','na-western-star-49x','na','heavy-rigid','refrigerated',9,46,NULL,'none',150400,85,1.12),
('na-western-star-49x-heavy-rigid-industrial-flatbed','na-western-star-49x','na','heavy-rigid','industrial-flatbed',12,35,NULL,'none',117700,88,1.05),
('na-western-star-49x-heavy-rigid-construction-tipper','na-western-star-49x','na','heavy-rigid','construction-tipper',12,12,NULL,'none',131900,90,1.12),
('na-western-star-49x-heavy-rigid-recycling-body','na-western-star-49x','na','heavy-rigid','recycling-body',10,24,NULL,'none',148200,88,1.18),
('na-western-star-49x-heavy-duty-tractor-none-45','na-western-star-49x','na','heavy-duty-tractor','none',45,NULL,45,'semi',201700,93,1.3),
('na-western-star-49x-heavy-duty-tractor-none-60','na-western-star-49x','na','heavy-duty-tractor','none',60,NULL,60,'semi',250700,95,1.48);
INSERT INTO tractopia.schema_migrations(version) VALUES ('0051_truck_catalogue');

-- 0052_truck_compatibility
-- Explicit shared body rules only. No cargo-by-model expansion. Capacities are net tonnes and m3.
CREATE TEMP TABLE rigid_scope(body text,scope text,forms text[]) ON COMMIT DROP;
INSERT INTO rigid_scope
SELECT 'dry-box',scope,ARRAY['palletized-goods','boxes-and-cartons','crates','bags-and-sacks']
FROM unnest(ARRAY[
 'household-appliances','consumer-electronics','furniture','textiles-and-clothing','footwear','paper-and-pulp','packaging-materials','printed-products',
 'automotive-components','tyres-and-wheels','industrial-tools','industrial-supplies','electrical-equipment','electronic-components',
 'mail-and-parcels','mixed-retail-goods','processed-food-canned-food','processed-food-pasta-and-noodles','processed-food-sugar-and-sweeteners',
 'processed-food-spices','processed-food-sauces-and-condiments','bakery-and-confectionery','non-alcoholic-beverages','alcoholic-beverages',
 'household-products-kitchenware','household-products-household-storage','household-products-home-accessories','household-products-garden-products',
 'personal-care-products-hygiene-products','personal-care-products-hair-care','personal-care-products-skin-care'
]) scope;
INSERT INTO rigid_scope
SELECT 'refrigerated',scope,ARRAY['palletized-goods','boxes-and-cartons','crates']
FROM unnest(ARRAY['fruit-and-vegetables','fish-and-seafood','meat-products','dairy-products-milk','dairy-products-cream','dairy-products-cheese','dairy-products-butter','dairy-products-yogurt','frozen-food','processed-food-prepared-meals']) scope;
INSERT INTO rigid_scope
SELECT 'industrial-flatbed',scope,ARRAY['palletized-goods','crates','bundles','rolls-and-coils']
FROM unnest(ARRAY['fabricated-metal-products-fasteners','fabricated-metal-products-wire-products','fabricated-metal-products-metal-fittings','industrial-tools','industrial-supplies','construction-materials','bricks-and-ceramics','forestry-and-timber-sawn-timber']) scope;
INSERT INTO rigid_scope
SELECT 'construction-tipper',scope,ARRAY['loose-dry-bulk']
FROM unnest(ARRAY['sand-and-aggregates']) scope;
-- Select dry, nonhazardous recyclable streams, not municipal, chemical, battery or medical waste.
INSERT INTO rigid_scope VALUES
 ('recycling-body','recyclable-materials-recovered-paper',ARRAY['loose-dry-bulk','bales','bundles']),
 ('recycling-body','recyclable-materials-recovered-plastics',ARRAY['loose-dry-bulk','bales']),
 ('recycling-body','recyclable-materials-recovered-glass',ARRAY['loose-dry-bulk']),
 ('recycling-body','recyclable-materials-scrap-metals',ARRAY['loose-dry-bulk']),
 ('recycling-body','recyclable-materials-recovered-textiles',ARRAY['bales','bags-and-sacks']);
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM rigid_scope r WHERE NOT EXISTS(SELECT 1 FROM tractopia.cargo_subcategories s WHERE s.code=r.scope OR s.category_code=r.scope)) THEN RAISE EXCEPTION 'Unknown rigid cargo scope'; END IF;
END $$;
INSERT INTO tractopia.truck_body_cargo_compatibility
SELECT DISTINCT r.body,s.code,m.transport_form_code
FROM rigid_scope r
JOIN tractopia.cargo_subcategories s ON s.code=r.scope OR s.category_code=r.scope
JOIN tractopia.cargo_items i ON i.subcategory_code=s.code
JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id AND m.transport_form_code=ANY(r.forms)
WHERE s.code<>'automotive-components-vehicle-batteries';
-- Status is the present regional market snapshot, not an historical production timeline.
CREATE FUNCTION tractopia.truck_market_eligible(p_model text,p_world text,p_game_year integer,p_market text)
RETURNS boolean LANGUAGE sql STABLE SET search_path=pg_catalog,tractopia AS $$
 SELECT EXISTS(SELECT 1 FROM tractopia.truck_models t JOIN tractopia.truck_families f ON f.code=t.family_code
 WHERE t.code=p_model AND t.world_id=p_world AND p_game_year>=f.available_from_year
 AND (p_market='used' OR (p_market='new' AND f.production_status='current')));
$$;
-- p_size uses m3 for rigid bodies, or the existing trailer category's capacity unit.
-- A vehicle can carry one body load OR one trailer load per check, never both.
CREATE FUNCTION tractopia.truck_can_carry(p_model text,p_world text,p_cargo_code text,p_form text,p_mass_t numeric,p_size numeric,p_game_year integer,p_trailer text DEFAULT NULL,p_container_ft integer DEFAULT NULL)
RETURNS boolean LANGUAGE sql STABLE SET search_path=pg_catalog,tractopia AS $$
 SELECT EXISTS(
 SELECT 1 FROM tractopia.truck_models t JOIN tractopia.truck_families f ON f.code=t.family_code
 WHERE t.code=p_model AND t.world_id=p_world AND f.available_from_year<=p_game_year
 AND p_mass_t>0 AND p_size>0
 AND (
  (p_trailer IS NULL AND p_container_ft IS NULL AND t.body_type<>'none' AND p_mass_t<=t.payload_t AND p_size<=t.capacity AND EXISTS(
   SELECT 1 FROM tractopia.cargo_items i
   JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id AND m.transport_form_code=p_form
   JOIN tractopia.truck_body_cargo_compatibility r ON r.body_type=t.body_type AND r.subcategory_code=i.subcategory_code AND r.transport_form_code=m.transport_form_code
   WHERE i.code=p_cargo_code
  ))
  OR (p_trailer IS NOT NULL AND t.coupling<>'none' AND p_mass_t<=t.trailer_payload_t AND EXISTS(
   SELECT 1 FROM tractopia.trailer_models tr JOIN tractopia.trailer_categories tc ON tc.code=tr.category_code
   WHERE tr.code=p_trailer AND tr.world_id=t.world_id AND tc.coupling=t.coupling
   AND (tc.code<>'low-loader' OR t.truck_class='heavy-duty-tractor')
   AND tractopia.trailer_can_carry(tr.code,p_cargo_code,p_form,p_mass_t,p_size,p_game_year,p_container_ft)
  ))
 ));
$$;
REVOKE ALL ON FUNCTION tractopia.truck_market_eligible(text,text,integer,text) FROM PUBLIC;
REVOKE ALL ON FUNCTION tractopia.truck_can_carry(text,text,text,text,numeric,numeric,integer,text,integer) FROM PUBLIC;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0052_truck_compatibility');
SAVEPOINT truck_regression;
DO $$
DECLARE light text; cold text; industrial text; tipper text; recycle text; tractor text; heavy text; drawbar text; eu_trailer text; na_trailer text; low_loader text; drawbar_trailer text; future text; old text; company bigint; player bigint; foreign_truck text; cargo text; low_cargo text; draw_cargo text; c record; t record;
BEGIN
 IF (SELECT count(*) FROM tractopia.truck_families)<>96 OR (SELECT count(*) FROM tractopia.truck_models)<>439 THEN RAISE EXCEPTION 'Truck catalogue count'; END IF;
 IF (SELECT count(*) FROM tractopia.cargo_items)<>3110 OR (SELECT count(*) FROM tractopia.cargo_item_transport_forms)<>7480 OR (SELECT count(*) FROM tractopia.trailer_models)<>300 OR (SELECT count(*) FROM tractopia.trailer_cargo_compatibility)<>1891 THEN RAISE EXCEPTION 'Existing catalogue changed'; END IF;
 IF (SELECT count(*) FROM tractopia.truck_body_cargo_compatibility)<>356 OR (SELECT count(DISTINCT i.id) FROM tractopia.cargo_items i JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id JOIN tractopia.truck_body_cargo_compatibility r ON r.subcategory_code=i.subcategory_code AND r.transport_form_code=m.transport_form_code)<>1552 THEN RAISE EXCEPTION 'Rigid coverage changed'; END IF;
 IF (SELECT count(*) FROM tractopia.truck_families WHERE production_status='current')<>78 OR (SELECT count(*) FROM tractopia.truck_families WHERE production_status='used-only')<>18 THEN RAISE EXCEPTION 'Market status count'; END IF;
 IF EXISTS(SELECT 1 FROM tractopia.truck_families f WHERE NOT EXISTS(SELECT 1 FROM tractopia.truck_models m WHERE m.family_code=f.code)) THEN RAISE EXCEPTION 'Empty family'; END IF;
 IF (SELECT count(*) FROM (SELECT DISTINCT world_id,truck_class FROM tractopia.truck_models) x)<>12 OR (SELECT count(*) FROM (SELECT DISTINCT world_id,f.production_status FROM tractopia.truck_models m JOIN tractopia.truck_families f USING(world_id) WHERE f.code=m.family_code) x)<>4 THEN RAISE EXCEPTION 'Regional class or status coverage'; END IF;
 IF EXISTS(SELECT 1 FROM tractopia.truck_body_cargo_compatibility r JOIN tractopia.cargo_subcategories s ON s.code=r.subcategory_code WHERE s.category_code IN ('passenger-vehicles','commercial-vehicles','live-animals','hazardous-waste','special-and-oversized-cargo','industrial-machinery') OR s.code='automotive-components-vehicle-batteries' OR r.transport_form_code IN ('bulk-liquid','powder-bulk','compressed-gas','liquefied-gas','wheeled-vehicles','live-animals','oversized-units','freight-containers')) THEN RAISE EXCEPTION 'Special goods enabled'; END IF;
 IF EXISTS(SELECT 1 FROM tractopia.truck_body_cargo_compatibility r JOIN tractopia.cargo_subcategories s ON s.code=r.subcategory_code WHERE s.category_code='frozen-food' AND r.body_type<>'refrigerated') THEN RAISE EXCEPTION 'Frozen cargo separation'; END IF;
 -- Every market listing gets a positive used check and a correct new/used/future/other-world check.
 FOR t IN SELECT m.*,f.production_status,f.available_from_year FROM tractopia.truck_models m JOIN tractopia.truck_families f ON f.code=m.family_code LOOP
  IF NOT tractopia.truck_market_eligible(t.code,t.world_id,2026,'used') OR tractopia.truck_market_eligible(t.code,t.world_id,2026,'new')<>(t.production_status='current')
     OR tractopia.truck_market_eligible(t.code,t.world_id,t.available_from_year-1,'used') OR tractopia.truck_market_eligible(t.code,CASE WHEN t.world_id='eu' THEN 'na' ELSE 'eu' END,2026,'new')
     OR tractopia.truck_market_eligible(t.code,t.world_id,2026,'lease') THEN RAISE EXCEPTION 'Market gate %',t.code; END IF;
 END LOOP;
 SELECT code INTO STRICT light FROM tractopia.truck_models WHERE world_id='eu' AND truck_class='light-rigid' AND body_type='dry-box' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT cold FROM tractopia.truck_models WHERE world_id='eu' AND truck_class='light-rigid' AND body_type='refrigerated' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT industrial FROM tractopia.truck_models WHERE world_id='eu' AND body_type='industrial-flatbed' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT tipper FROM tractopia.truck_models WHERE world_id='eu' AND body_type='construction-tipper' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT recycle FROM tractopia.truck_models WHERE world_id='eu' AND body_type='recycling-body' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT tractor FROM tractopia.truck_models WHERE world_id='eu' AND truck_class='standard-tractor' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT heavy FROM tractopia.truck_models WHERE world_id='eu' AND truck_class='heavy-duty-tractor' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT drawbar FROM tractopia.truck_models WHERE world_id='eu' AND coupling='drawbar' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT eu_trailer FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='dry-van' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT na_trailer FROM tractopia.trailer_models WHERE world_id='na' AND category_code='dry-van' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT low_loader FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='low-loader' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT drawbar_trailer FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='drawbar' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT foreign_truck FROM tractopia.truck_models WHERE world_id='na' ORDER BY code LIMIT 1;
 cargo:='consumer-leather-dress-shoes';
 IF NOT tractopia.truck_can_carry(light,'eu',cargo,'boxes-and-cartons',2,5,2026)
 OR tractopia.truck_can_carry(light,'eu',cargo,'boxes-and-cartons',5,5,2026)
 OR tractopia.truck_can_carry(light,'eu',cargo,'boxes-and-cartons',1,999,2026)
 OR tractopia.truck_can_carry(light,'eu',cargo,'boxes-and-cartons',0,5,2026)
 OR tractopia.truck_can_carry(light,'eu',cargo,'boxes-and-cartons',NULL,5,2026)
 OR tractopia.truck_can_carry(light,'na',cargo,'boxes-and-cartons',1,5,2026)
 OR tractopia.truck_can_carry(light,'eu',cargo,'boxes-and-cartons',1,5,2026,eu_trailer)
 THEN RAISE EXCEPTION 'Light rigid boundary'; END IF;
 IF NOT tractopia.truck_can_carry(cold,'eu','food-frozen-peas','boxes-and-cartons',1,5,2026)
 OR tractopia.truck_can_carry(light,'eu','food-frozen-peas','boxes-and-cartons',1,5,2026)
 OR tractopia.truck_can_carry(cold,'eu',cargo,'boxes-and-cartons',1,5,2026)
 OR NOT tractopia.truck_can_carry(tipper,'eu','construction-washed-construction-sand','loose-dry-bulk',5,5,2026)
 OR NOT tractopia.truck_can_carry(recycle,'eu','waste-recovered-corrugated-cardboard','bales',1,5,2026)
 OR tractopia.truck_can_carry(recycle,'eu','waste-spent-lead-acid-batteries','individual-units',1,5,2026)
 OR tractopia.truck_can_carry(industrial,'eu','transport-city-cars','wheeled-vehicles',1,5,2026)
 THEN RAISE EXCEPTION 'Body specialization'; END IF;
 IF NOT tractopia.truck_can_carry(tractor,'eu',cargo,'boxes-and-cartons',5,5,2026,eu_trailer)
 OR tractopia.truck_can_carry(tractor,'eu',cargo,'boxes-and-cartons',5,5,2026)
 OR tractopia.truck_can_carry(tractor,'eu',cargo,'boxes-and-cartons',5,5,2026,na_trailer)
 OR tractopia.truck_can_carry(tractor,'eu',cargo,'boxes-and-cartons',30,5,2026,eu_trailer)
 OR tractopia.truck_can_carry(tractor,'eu',cargo,'boxes-and-cartons',5,5,2026,drawbar_trailer)
 OR tractopia.truck_can_carry(drawbar,'eu',cargo,'boxes-and-cartons',5,5,2026,eu_trailer)
 OR NOT tractopia.truck_can_carry(drawbar,'eu',cargo,'boxes-and-cartons',5,5,2026,drawbar_trailer)
 OR tractopia.truck_can_carry(drawbar,'eu',cargo,'boxes-and-cartons',13,5,2026,drawbar_trailer)
 THEN RAISE EXCEPTION 'Coupling or payload rules'; END IF;
 SELECT i.code,m.transport_form_code INTO STRICT c FROM tractopia.cargo_items i JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id JOIN tractopia.trailer_cargo_compatibility r ON r.subcategory_code=i.subcategory_code AND r.transport_form_code=m.transport_form_code WHERE r.category_code='low-loader' ORDER BY i.code,m.transport_form_code LIMIT 1;
 IF NOT tractopia.truck_can_carry(heavy,'eu',c.code,c.transport_form_code,30,5,2026,low_loader) OR tractopia.truck_can_carry(tractor,'eu',c.code,c.transport_form_code,1,1,2026,low_loader) THEN RAISE EXCEPTION 'Heavy transport'; END IF;
 -- Verify every rigid body rule actually applies to one existing cargo form and check all models for a valid example.
 FOR t IN SELECT m.*,f.available_from_year FROM tractopia.truck_models m JOIN tractopia.truck_families f ON f.code=m.family_code WHERE m.body_type<>'none' LOOP
  SELECT i.code,r.transport_form_code INTO STRICT c FROM tractopia.truck_body_cargo_compatibility r JOIN tractopia.cargo_items i ON i.subcategory_code=r.subcategory_code JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id AND m.transport_form_code=r.transport_form_code WHERE r.body_type=t.body_type ORDER BY i.code,r.transport_form_code LIMIT 1;
  IF NOT tractopia.truck_can_carry(t.code,t.world_id,c.code,c.transport_form_code,t.payload_t,t.capacity,2026)
   OR tractopia.truck_can_carry(t.code,t.world_id,c.code,c.transport_form_code,t.payload_t+1,t.capacity,2026)
   OR tractopia.truck_can_carry(t.code,t.world_id,c.code,c.transport_form_code,t.payload_t,t.capacity+1,2026)
   OR tractopia.truck_can_carry(t.code,t.world_id,c.code,c.transport_form_code,1,1,t.available_from_year-1)
  THEN RAISE EXCEPTION 'Rigid capacity or era gate %',t.code; END IF;
 END LOOP;
 INSERT INTO tractopia.players(username,role) VALUES ('car0066-regression-'||txid_current(),'player') RETURNING id INTO player;
 INSERT INTO tractopia.companies(world_id,name,headquarters,owner_id) VALUES('eu','CAR0066 test','Hamburg',player) RETURNING id INTO company;
 INSERT INTO tractopia.company_trucks(company_id,world_id,model_code) VALUES(company,'eu',light);
 BEGIN INSERT INTO tractopia.company_trucks(company_id,world_id,model_code) VALUES(company,'eu',foreign_truck); RAISE EXCEPTION 'Cross-world truck'; EXCEPTION WHEN foreign_key_violation THEN NULL; END;
 BEGIN INSERT INTO tractopia.company_trucks(company_id,world_id,model_code,condition_pct) VALUES(company,'eu',light,101); RAISE EXCEPTION 'Invalid condition'; EXCEPTION WHEN check_violation THEN NULL; END;
 IF has_table_privilege('tractopia_local_api','tractopia.company_trucks','SELECT') OR has_table_privilege('tractopia_local_api','tractopia.company_trucks','INSERT') OR NOT has_table_privilege('tractopia_local_api','tractopia.truck_models','SELECT') THEN RAISE EXCEPTION 'API permissions'; END IF;
 RAISE NOTICE 'PASS CAR-006.6: complete market gates, rigid cargo and size, trailer coupling, special freight, ownership, permissions';
END $$;
ROLLBACK TO SAVEPOINT truck_regression;
COMMIT;
SELECT world_id,count(*) AS configurations FROM tractopia.truck_models GROUP BY world_id ORDER BY world_id;
