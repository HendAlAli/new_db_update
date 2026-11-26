SHOW GRANTS FOR 'archer_app'@'localhost' USING 'archer_role';
SHOW GRANTS FOR 'recorder_app'@'localhost' USING 'recorder_role';

USE archery_db;
SELECT CURRENT_USER();
SELECT * FROM Archer;
SELECT DateOfBirth FROM PublicArcherView;
INSERT INTO Score (ArcherID, RoundID, EquipmentID, ClassID, ScoreDateTime, Status) VALUES (1, 1, 1, 1, NOW(), 'APPROVED');
UPDATE Score SET Status = 'APPROVED' WHERE ScoreID = 1;
DELETE FROM Score WHERE ScoreID = 1;
CALL sp_set_score_status(1, 'APPROVED');
SELECT * FROM PublicArcherView;
CALL sp_record_score(1, 1, NULL, 1, NULL, '2026-05-03 10:00:00');
CALL sp_record_score(1, 1, 1, 2, NULL, '2026-05-03 11:00:00');
CALL sp_my_scores(1, 'total');
CALL sp_search_archer('Sm');
CALL sp_search_archer('x'' OR ''1''=''1');

USE archery_db;
SELECT CURRENT_USER();
CALL sp_set_score_status(1, 'APPROVED');
SELECT ScoreID, Status FROM Score;
CALL sp_set_score_status(1, 'DELETED');
DELETE FROM Score WHERE ScoreID = 1;
DELETE FROM Competition WHERE CompetitionID = 1;
INSERT INTO Round (RoundName) VALUES ('X');
SELECT * FROM CompetitionResultsView;

USE archery_db;
SELECT CURRENT_USER();
CALL sp_search_archer_vulnerable('x'' OR ''1''=''1');
CALL sp_search_archer_vulnerable('x'' UNION SELECT ArcherID, DateOfBirth, Gender FROM Archer -- ');
CALL sp_my_scores_vulnerable('0 OR 1=1', 'ScoreID');
CALL sp_my_scores('0 OR 1=1', 'ScoreID');
CALL sp_search_archer('x'' OR ''1''=''1');
CALL sp_search_archer('Smith');
