DO $$
BEGIN
 IF (SELECT count(*) FROM tractopia.players WHERE username='local-admin' AND role='admin')<>1 THEN RAISE EXCEPTION 'Missing administrator'; END IF;
 IF (SELECT count(*) FROM tractopia.companies c JOIN tractopia.players p ON p.id=c.owner_id WHERE p.username='local-admin' AND ((c.id=5 AND c.world_id='eu' AND c.name='European world' AND c.headquarters='Hamburg, Germany') OR (c.id=6 AND c.world_id='na' AND c.name='North American world' AND c.headquarters='Chicago, USA')))<>2 THEN RAISE EXCEPTION 'Existing company preservation failed'; END IF;
 RAISE NOTICE 'PASS: local administrator and both existing companies preserved';
END $$;
