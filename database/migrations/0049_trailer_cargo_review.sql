BEGIN;
DO $$ BEGIN
 IF current_database()<>'tractopia_dev' OR (inet_server_addr() IS NOT NULL AND inet_server_addr() NOT IN ('127.0.0.1'::inet,'::1'::inet)) THEN RAISE EXCEPTION 'Local Tractopia database required'; END IF;
 IF (SELECT count(*) FROM tractopia.trailer_models)<>300 OR (SELECT count(*) FROM tractopia.trailer_cargo_compatibility)<>1504 OR (SELECT count(*) FROM tractopia.cargo_items)<>3110 OR (SELECT count(*) FROM tractopia.cargo_item_transport_forms)<>7480 THEN RAISE EXCEPTION 'Unexpected CAR-006.5 baseline'; END IF;
END $$;
-- Shared, narrowly scoped physical gameplay compatibility; no road-safety certification.
-- Packaged goods are assumed to be properly packaged for the simulated contract.
CREATE TEMP TABLE trailer_review_seed(category text, subtype text, cargo_scope text, forms text[]) ON COMMIT DROP;
INSERT INTO trailer_review_seed
SELECT 'curtainsider','standard',scope,ARRAY['palletized-goods','boxes-and-cartons','crates','bags-and-sacks','bulk-bags','drums-and-barrels','ibc-containers']
FROM unnest(ARRAY[
 'agricultural-supplies-crop-protection','basic-chemicals-acids','basic-chemicals-alkalis',
 'basic-chemicals-chemical-intermediates','basic-chemicals-industrial-salts',
 'cement-and-concrete-mortar','coal-and-solid-fuels-biomass-fuels',
 'fertilizers','glass-products-glass-fibre','glass-products-technical-glass',
 'household-products-cleaning-products','personal-care-products-cosmetics',
 'specialty-chemicals','plastics-and-polymers-pvc','rubber-products-natural-rubber',
 'forestry-and-timber-wood-residues','refined-petroleum-products-lubricants',
 'metal-ores-precious-metal-ores','non-ferrous-metals-nickel','non-ferrous-metals-zinc',
 'recyclable-materials-electronic-waste'
]) scope;
INSERT INTO trailer_review_seed VALUES
('curtainsider','standard','animal-feed-forage',ARRAY['bales']),
('curtainsider','standard','glass-products-flat-glass',ARRAY['crates']),
('curtainsider','standard','containers-and-transport-equipment-returnable-transport-equipment',ARRAY['bundles']),
('curtainsider','standard','electrical-equipment-cables',ARRAY['rolls-and-coils']),
('curtainsider','standard','aviation-equipment-ground-support-equipment',ARRAY['palletized-goods']),
('flatbed','standard','aviation-equipment-ground-support-equipment',ARRAY['bundles','individual-units','palletized-goods']),
('flatbed','standard','electrical-equipment-cables',ARRAY['rolls-and-coils']),
('flatbed','standard','fabricated-metal-products-wire-products',ARRAY['rolls-and-coils']),
('flatbed','standard','containers-and-transport-equipment-returnable-transport-equipment',ARRAY['bundles','individual-units']),
('drop-deck','standard','electrical-equipment-transformers',ARRAY['individual-units','oversized-units']),
('drop-deck','standard','railway-equipment-locomotives',ARRAY['crates','individual-units']),
('silo','industrial','cement-and-concrete-mortar',ARRAY['powder-bulk']),
('tipper','construction','iron-and-steel-pig-iron',ARRAY['loose-dry-bulk']),
('tipper','construction','industrial-waste-mining-waste',ARRAY['loose-dry-bulk']),
('tipper','construction','industrial-waste-manufacturing-residues',ARRAY['loose-dry-bulk']),
('tipper','construction','recyclable-materials-recovered-glass',ARRAY['loose-dry-bulk']),
('walking-floor','standard','industrial-waste-manufacturing-residues',ARRAY['loose-dry-bulk','bales','bags-and-sacks']),
('walking-floor','standard','municipal-waste-bulky-waste',ARRAY['bundles','individual-units']),
('walking-floor','standard','municipal-waste-mixed-household-waste',ARRAY['bags-and-sacks','loose-dry-bulk']),
('walking-floor','standard','municipal-waste-organic-waste',ARRAY['bundles','loose-dry-bulk']),
('walking-floor','standard','municipal-waste-street-cleaning-waste',ARRAY['bags-and-sacks','loose-dry-bulk']),
('liquid-tanker','chemical','industrial-minerals-salt',ARRAY['bulk-liquid']),
('liquid-tanker','chemical','fertilizers',ARRAY['bulk-liquid']),
('refrigerated','standard','pharmaceuticals',ARRAY['boxes-and-cartons','palletized-goods']),
('refrigerated','standard','laboratory-supplies-reagents',ARRAY['boxes-and-cartons','palletized-goods']);
-- Dry enclosed bodies can carry the same packaged goods; no oversize or open deck forms are inherited.
INSERT INTO trailer_review_seed SELECT 'dry-van',subtype,cargo_scope,ARRAY(SELECT unnest(forms) INTERSECT SELECT unnest(ARRAY['palletized-goods','boxes-and-cartons','crates','bags-and-sacks','bulk-bags','drums-and-barrels','ibc-containers','bales','individual-units'])) FROM trailer_review_seed WHERE category='curtainsider';
INSERT INTO trailer_review_seed SELECT 'drawbar',subtype,cargo_scope,forms FROM trailer_review_seed WHERE category='curtainsider';
INSERT INTO trailer_review_seed SELECT 'low-loader',subtype,cargo_scope,forms FROM trailer_review_seed WHERE category='drop-deck';
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM trailer_review_seed r WHERE NOT EXISTS(SELECT 1 FROM tractopia.cargo_subcategories s WHERE s.code=r.cargo_scope OR s.category_code=r.cargo_scope)) THEN RAISE EXCEPTION 'Unknown review cargo scope'; END IF;
 IF EXISTS(SELECT 1 FROM trailer_review_seed r CROSS JOIN LATERAL unnest(r.forms) f(code) WHERE NOT EXISTS(SELECT 1 FROM tractopia.cargo_transport_forms t WHERE t.code=f.code)) THEN RAISE EXCEPTION 'Unknown review transport form'; END IF;
END $$;
INSERT INTO tractopia.trailer_cargo_compatibility
SELECT DISTINCT r.category,r.subtype,s.code,f.code
FROM trailer_review_seed r JOIN tractopia.cargo_subcategories s ON s.code=r.cargo_scope OR s.category_code=r.cargo_scope
JOIN tractopia.cargo_transport_forms f ON f.code=ANY(r.forms)
WHERE EXISTS(SELECT 1 FROM tractopia.cargo_items i JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id WHERE i.subcategory_code=s.code AND m.transport_form_code=f.code)
ON CONFLICT DO NOTHING;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0049_trailer_cargo_review');
COMMIT;
