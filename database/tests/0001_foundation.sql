DO $$
BEGIN
 IF (SELECT count(*) FROM tractopia.worlds) <> 2 THEN RAISE EXCEPTION 'Expected two worlds'; END IF;
 IF NOT EXISTS(SELECT 1 FROM tractopia.worlds WHERE id='eu' AND currency='EUR') OR NOT EXISTS(SELECT 1 FROM tractopia.worlds WHERE id='na' AND currency='USD') THEN RAISE EXCEPTION 'Incorrect world currency'; END IF;
 IF (SELECT count(*) FROM tractopia.game_clocks WHERE paused) <> 2 THEN RAISE EXCEPTION 'Expected two paused development clocks'; END IF;
 RAISE NOTICE 'PASS: independent world identities, currencies and paused clocks';
END $$;
