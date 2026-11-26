CREATE DATABASE IF NOT EXISTS archery_db;
USE archery_db;

DROP VIEW IF EXISTS PublicArcherView;

DROP TABLE IF EXISTS Arrow;
DROP TABLE IF EXISTS Equivalency;
DROP TABLE IF EXISTS ArcheryEnd;
DROP TABLE IF EXISTS ArcheryRange;
DROP TABLE IF EXISTS Score;
DROP TABLE IF EXISTS Competition;
DROP TABLE IF EXISTS Archer;
DROP TABLE IF EXISTS Round;
DROP TABLE IF EXISTS Class;
DROP TABLE IF EXISTS Equipment;

CREATE TABLE Equipment (
    EquipmentID INT AUTO_INCREMENT PRIMARY KEY,
    EquipmentName ENUM('Recurve', 'Compound', 'Recurve Barebow', 'Compound Barebow', 'Longbow') NOT NULL
);

CREATE TABLE Class (
    ClassID INT AUTO_INCREMENT PRIMARY KEY,
    ClassName VARCHAR(30) NOT NULL,
    Gender ENUM('M', 'F') NOT NULL,
    MinAge TINYINT UNSIGNED,
    MaxAge TINYINT UNSIGNED,
    CONSTRAINT CK_ValidAgeRange CHECK ((MinAge IS NULL OR MaxAge IS NULL) OR MaxAge >= MinAge)
);

CREATE TABLE Round (
    RoundID INT AUTO_INCREMENT PRIMARY KEY,
    RoundName VARCHAR(30) NOT NULL
);

CREATE TABLE Archer (
    ArcherID INT AUTO_INCREMENT PRIMARY KEY,
    FirstName VARCHAR(30),
    LastName VARCHAR(30),
    Gender ENUM('M', 'F') NOT NULL,
    DateOfBirth DATE NOT NULL,
    DefaultEquipmentID INT,
    CONSTRAINT FK_ArcherDefaultEquipment FOREIGN KEY (DefaultEquipmentID) REFERENCES Equipment (EquipmentID),
    CONSTRAINT CK_ReasonableDOB CHECK (DateOfBirth > '1880-01-01'),

    CONSTRAINT CK_ArcherHasName CHECK (FirstName IS NOT NULL OR LastName IS NOT NULL)
);

CREATE TABLE Competition (
    CompetitionID INT AUTO_INCREMENT PRIMARY KEY,
    BaseRoundID INT NOT NULL,
    CompetitionName VARCHAR(30),
    CompetitionDate DATE NOT NULL,
    IsChampionship BOOL NOT NULL DEFAULT FALSE,
    CONSTRAINT FK_CompetitionBaseRound FOREIGN KEY (BaseRoundID) REFERENCES Round (RoundID)
);

CREATE TABLE Score (
    ScoreID INT AUTO_INCREMENT PRIMARY KEY,
    ArcherID INT NOT NULL,
    RoundID INT NOT NULL,

    EquipmentID INT NULL,
    ClassID INT NOT NULL,
    CompetitionID INT NULL,
    ScoreDateTime DATETIME NOT NULL,
    Status ENUM('STAGED', 'APPROVED', 'REJECTED') DEFAULT 'STAGED',
    CONSTRAINT fkScoreArcher      FOREIGN KEY (ArcherID)      REFERENCES Archer (ArcherID),
    CONSTRAINT fkScoreRound       FOREIGN KEY (RoundID)       REFERENCES Round (RoundID),
    CONSTRAINT fkScoreEquipment   FOREIGN KEY (EquipmentID)   REFERENCES Equipment (EquipmentID),
    CONSTRAINT fkScoreClass       FOREIGN KEY (ClassID)       REFERENCES Class (ClassID),
    CONSTRAINT fkScoreCompetition FOREIGN KEY (CompetitionID) REFERENCES Competition (CompetitionID)
);

CREATE TABLE ArcheryRange (
    ArcheryRangeID INT AUTO_INCREMENT PRIMARY KEY,
    RoundID INT NOT NULL,
    RangeNumber TINYINT UNSIGNED NOT NULL,
    Distance TINYINT UNSIGNED NOT NULL,
    NumberOfEnds TINYINT UNSIGNED NOT NULL,

    FaceSize ENUM('122cm', '120cm', '80cm') NOT NULL,
    CONSTRAINT UQ_RangeNumberInRound UNIQUE (RoundID, RangeNumber),
    CONSTRAINT FK_RangeRound FOREIGN KEY (RoundID) REFERENCES Round (RoundID),
    CONSTRAINT CK_ValidDistance CHECK (Distance IN (20, 30, 40, 50, 60, 70, 90)),
    CONSTRAINT CK_ValidNumberOfEnds CHECK (NumberOfEnds IN (5, 6))
);

CREATE TABLE ArcheryEnd (
    ArcheryEndID INT AUTO_INCREMENT PRIMARY KEY,
    ScoreID INT NOT NULL,
    ArcheryRangeID INT NOT NULL,
    EndNumber TINYINT UNSIGNED NOT NULL,
    CONSTRAINT UQ_EndPosition UNIQUE (ScoreID, ArcheryRangeID, EndNumber),
    CONSTRAINT FK_EndScore FOREIGN KEY (ScoreID) REFERENCES Score (ScoreID),
    CONSTRAINT FK_EndRange FOREIGN KEY (ArcheryRangeID) REFERENCES ArcheryRange (ArcheryRangeID),
    CONSTRAINT CK_ValidEndNumber CHECK (EndNumber BETWEEN 1 AND 6)
);

CREATE TABLE Equivalency (
    BaseRoundID INT NOT NULL,
    EquivRoundID INT NOT NULL,
    ClassID INT NOT NULL,
    EquipmentID INT NOT NULL,
    ValidFrom DATE NOT NULL,
    ValidTo DATE,
    CONSTRAINT PK_Equivalency PRIMARY KEY (ClassID, EquipmentID, BaseRoundID, ValidFrom),
    CONSTRAINT CK_ValidToMoreThanValidFrom CHECK (ValidTo >= ValidFrom OR ValidTo IS NULL),
    CONSTRAINT FK_EquivalencyBaseRound  FOREIGN KEY (BaseRoundID)  REFERENCES Round (RoundID),
    CONSTRAINT FK_EquivalencyEquivRound FOREIGN KEY (EquivRoundID) REFERENCES Round (RoundID),
    CONSTRAINT FK_EquivalencyClass      FOREIGN KEY (ClassID)      REFERENCES Class (ClassID),
    CONSTRAINT FK_EquivalencyEquipment  FOREIGN KEY (EquipmentID)  REFERENCES Equipment (EquipmentID)
);

CREATE TABLE Arrow (
    ArrowID INT AUTO_INCREMENT PRIMARY KEY,
    ArcheryEndID INT NOT NULL,

    ArrowNumber TINYINT UNSIGNED NOT NULL,
    ArrowValue TINYINT UNSIGNED NOT NULL,
    IsX BOOL NOT NULL DEFAULT FALSE,
    CONSTRAINT FK_ArrowEnd FOREIGN KEY (ArcheryEndID) REFERENCES ArcheryEnd (ArcheryEndID) ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT UQ_ArrowNumberInEnd UNIQUE (ArcheryEndID, ArrowNumber),
    CONSTRAINT CK_ArrowValue CHECK (ArrowValue BETWEEN 0 AND 10),
    CONSTRAINT CK_ArrowNumber CHECK (ArrowNumber BETWEEN 1 AND 6),
    CONSTRAINT CK_ArrowXis10 CHECK ((IsX = TRUE AND ArrowValue = 10) OR IsX = FALSE)
);

DROP TRIGGER IF EXISTS TR_ArcheryRangeFaceSizeCollapseBeforeInsert;
DROP TRIGGER IF EXISTS TR_ArcheryRangeFaceSizeCollapseBeforeUpdate;
DROP TRIGGER IF EXISTS TR_ArcheryEndRangeRoundConsistency;
DROP TRIGGER IF EXISTS TR_ArcheryEndRangeRoundConsistencyBeforeUpdate;
DROP TRIGGER IF EXISTS TR_ArcheryEndNumberWithinRange;
DROP TRIGGER IF EXISTS TR_ArcheryEndNumberWithinRangeBeforeUpdate;
DROP TRIGGER IF EXISTS TR_ScoreValidationBeforeInsert;
DROP TRIGGER IF EXISTS TR_ScoreValidationBeforeUpdate;
DROP TRIGGER IF EXISTS TR_EquivalencyNoOverlapBeforeInsert;
DROP TRIGGER IF EXISTS TR_EquivalencyNoOverlapBeforeUpdate;
DROP TRIGGER IF EXISTS TR_ArrowDescendingOrderBeforeInsert;
DROP TRIGGER IF EXISTS TR_ArrowDescendingOrderBeforeUpdate;

DELIMITER //

CREATE TRIGGER TR_ArcheryRangeFaceSizeCollapseBeforeInsert
BEFORE INSERT ON ArcheryRange
FOR EACH ROW
BEGIN
    IF NEW.FaceSize = '122cm' THEN
        SET NEW.FaceSize = '120cm';
    END IF;
END//

CREATE TRIGGER TR_ArcheryRangeFaceSizeCollapseBeforeUpdate
BEFORE UPDATE ON ArcheryRange
FOR EACH ROW
BEGIN
    IF OLD.FaceSize = '120cm' AND NEW.FaceSize = '122cm' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'FaceSize 120cm and 122cm are considered equivalent. Please use 120cm.';
    END IF;
    IF OLD.FaceSize != '120cm' AND NEW.FaceSize = '122cm' THEN
        SET NEW.FaceSize = '120cm';
    END IF;
END//

CREATE TRIGGER TR_ArcheryEndRangeRoundConsistency
BEFORE INSERT ON ArcheryEnd
FOR EACH ROW
BEGIN
    DECLARE RangeRoundID INT;
    DECLARE ScoreRoundID INT;

    SELECT RoundID INTO RangeRoundID FROM ArcheryRange WHERE ArcheryRangeID = NEW.ArcheryRangeID;
    SELECT RoundID INTO ScoreRoundID FROM Score WHERE ScoreID = NEW.ScoreID;

    IF RangeRoundID != ScoreRoundID THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = "ArcheryEnd's ArcheryRange and Score RoundIDs must match.";
    END IF;
END//

CREATE TRIGGER TR_ArcheryEndRangeRoundConsistencyBeforeUpdate
BEFORE UPDATE ON ArcheryEnd
FOR EACH ROW
BEGIN
    DECLARE RangeRoundID INT;
    DECLARE ScoreRoundID INT;

    SELECT RoundID INTO RangeRoundID FROM ArcheryRange WHERE ArcheryRangeID = NEW.ArcheryRangeID;
    SELECT RoundID INTO ScoreRoundID FROM Score WHERE ScoreID = NEW.ScoreID;

    IF RangeRoundID != ScoreRoundID THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = "ArcheryEnd's ArcheryRange and Score RoundIDs must match.";
    END IF;
END//

CREATE TRIGGER TR_ArcheryEndNumberWithinRange
BEFORE INSERT ON ArcheryEnd
FOR EACH ROW
BEGIN
    DECLARE MaxEnds TINYINT UNSIGNED;
    SELECT NumberOfEnds INTO MaxEnds FROM ArcheryRange WHERE ArcheryRangeID = NEW.ArcheryRangeID;

    IF NEW.EndNumber > MaxEnds THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'EndNumber exceeds the number of ends defined for this range.';
    END IF;
END//

CREATE TRIGGER TR_ArcheryEndNumberWithinRangeBeforeUpdate
BEFORE UPDATE ON ArcheryEnd
FOR EACH ROW
BEGIN
    DECLARE MaxEnds TINYINT UNSIGNED;
    SELECT NumberOfEnds INTO MaxEnds FROM ArcheryRange WHERE ArcheryRangeID = NEW.ArcheryRangeID;

    IF NEW.EndNumber > MaxEnds THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'EndNumber exceeds the number of ends defined for this range.';
    END IF;
END//

CREATE TRIGGER TR_ScoreValidationBeforeInsert
BEFORE INSERT ON Score
FOR EACH ROW
BEGIN
    DECLARE v_DefaultEquipID INT;
    DECLARE v_ArcherGender ENUM('M', 'F');
    DECLARE v_ArcherDOB DATE;
    DECLARE v_ArcherAge INT;
    DECLARE v_ClassGender ENUM('M', 'F');
    DECLARE v_MinAge TINYINT UNSIGNED;
    DECLARE v_MaxAge TINYINT UNSIGNED;
    DECLARE v_CompBaseRoundID INT;
    DECLARE v_CompDate DATE;
    DECLARE v_ValidEquivCount INT DEFAULT 0;
    DECLARE v_TotalRanges INT;
    DECLARE v_NonSixEndRanges INT;

    SELECT DefaultEquipmentID, Gender, DateOfBirth
      INTO v_DefaultEquipID, v_ArcherGender, v_ArcherDOB
      FROM Archer
     WHERE ArcherID = NEW.ArcherID;

    IF NEW.EquipmentID IS NULL THEN
        IF v_DefaultEquipID IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'EquipmentID is NULL and Archer has no DefaultEquipmentID set.';
        END IF;
        SET NEW.EquipmentID = v_DefaultEquipID;
    END IF;

    SELECT Gender, MinAge, MaxAge
      INTO v_ClassGender, v_MinAge, v_MaxAge
      FROM Class
     WHERE ClassID = NEW.ClassID;

    IF v_ArcherGender != v_ClassGender THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Score ClassID gender does not match Archer gender.';
    END IF;

    SET v_ArcherAge = TIMESTAMPDIFF(YEAR, v_ArcherDOB, DATE(NEW.ScoreDateTime));

    IF (v_MinAge IS NOT NULL AND v_ArcherAge < v_MinAge) OR
       (v_MaxAge IS NOT NULL AND v_ArcherAge > v_MaxAge) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Archer age on ScoreDateTime falls outside the specified Class age range.';
    END IF;

    IF NEW.CompetitionID IS NOT NULL THEN
        SELECT BaseRoundID, CompetitionDate
          INTO v_CompBaseRoundID, v_CompDate
          FROM Competition
         WHERE CompetitionID = NEW.CompetitionID;

        IF NEW.RoundID != v_CompBaseRoundID THEN
            SELECT COUNT(*) INTO v_ValidEquivCount
              FROM Equivalency
             WHERE BaseRoundID = v_CompBaseRoundID
               AND EquivRoundID = NEW.RoundID
               AND ClassID = NEW.ClassID
               AND EquipmentID = NEW.EquipmentID
               AND ValidFrom <= v_CompDate
               AND (ValidTo IS NULL OR ValidTo >= v_CompDate);

            IF v_ValidEquivCount = 0 THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Score RoundID does not match Competition BaseRoundID or an active Equivalency on CompetitionDate.';
            END IF;
        END IF;
    ELSE
        SELECT COUNT(*) INTO v_TotalRanges FROM ArcheryRange WHERE RoundID = NEW.RoundID;
        SELECT COUNT(*) INTO v_NonSixEndRanges FROM ArcheryRange WHERE RoundID = NEW.RoundID AND NumberOfEnds != 6;

        IF v_TotalRanges != 1 OR v_NonSixEndRanges > 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Scores without a competition must have a single round with a range of 6 ends only.';
        END IF;
    END IF;
END//

CREATE TRIGGER TR_ScoreValidationBeforeUpdate
BEFORE UPDATE ON Score
FOR EACH ROW
BEGIN
    DECLARE v_ArcherGender ENUM('M', 'F');
    DECLARE v_ArcherDOB DATE;
    DECLARE v_ArcherAge INT;
    DECLARE v_ClassGender ENUM('M', 'F');
    DECLARE v_MinAge TINYINT UNSIGNED;
    DECLARE v_MaxAge TINYINT UNSIGNED;
    DECLARE v_CompBaseRoundID INT;
    DECLARE v_CompDate DATE;
    DECLARE v_ValidEquivCount INT DEFAULT 0;
    DECLARE v_TotalRanges INT;
    DECLARE v_NonSixEndRanges INT;

    IF NEW.EquipmentID IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Score EquipmentID cannot be updated to NULL.';
    END IF;

    SELECT Gender, DateOfBirth
      INTO v_ArcherGender, v_ArcherDOB
      FROM Archer
     WHERE ArcherID = NEW.ArcherID;

    SELECT Gender, MinAge, MaxAge
      INTO v_ClassGender, v_MinAge, v_MaxAge
      FROM Class
     WHERE ClassID = NEW.ClassID;

    IF v_ArcherGender != v_ClassGender THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Score ClassID gender does not match Archer gender.';
    END IF;

    SET v_ArcherAge = TIMESTAMPDIFF(YEAR, v_ArcherDOB, DATE(NEW.ScoreDateTime));

    IF (v_MinAge IS NOT NULL AND v_ArcherAge < v_MinAge) OR
       (v_MaxAge IS NOT NULL AND v_ArcherAge > v_MaxAge) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Archer age on ScoreDateTime falls outside the specified Class age range.';
    END IF;

    IF NEW.CompetitionID IS NOT NULL THEN
        SELECT BaseRoundID, CompetitionDate
          INTO v_CompBaseRoundID, v_CompDate
          FROM Competition
         WHERE CompetitionID = NEW.CompetitionID;

        IF NEW.RoundID != v_CompBaseRoundID THEN
            SELECT COUNT(*) INTO v_ValidEquivCount
              FROM Equivalency
             WHERE BaseRoundID = v_CompBaseRoundID
               AND EquivRoundID = NEW.RoundID
               AND ClassID = NEW.ClassID
               AND EquipmentID = NEW.EquipmentID
               AND ValidFrom <= v_CompDate
               AND (ValidTo IS NULL OR ValidTo >= v_CompDate);

            IF v_ValidEquivCount = 0 THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Score RoundID does not match Competition BaseRoundID or an active Equivalency on CompetitionDate.';
            END IF;
        END IF;
    ELSE
        SELECT COUNT(*) INTO v_TotalRanges FROM ArcheryRange WHERE RoundID = NEW.RoundID;
        SELECT COUNT(*) INTO v_NonSixEndRanges FROM ArcheryRange WHERE RoundID = NEW.RoundID AND NumberOfEnds != 6;

        IF v_TotalRanges != 1 OR v_NonSixEndRanges > 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Scores without a competition must have a single round with a range of 6 ends only.';
        END IF;
    END IF;
END//

CREATE TRIGGER TR_EquivalencyNoOverlapBeforeInsert
BEFORE INSERT ON Equivalency
FOR EACH ROW
BEGIN
    DECLARE v_OverlapCount INT DEFAULT 0;

    SELECT COUNT(*) INTO v_OverlapCount
      FROM Equivalency
     WHERE ClassID = NEW.ClassID
       AND EquipmentID = NEW.EquipmentID
       AND BaseRoundID = NEW.BaseRoundID
       AND (NEW.ValidTo IS NULL OR ValidFrom <= NEW.ValidTo)
       AND (ValidTo IS NULL OR ValidTo >= NEW.ValidFrom);

    IF v_OverlapCount > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Equivalency date range overlaps with an existing rule for the same Class, Equipment, and BaseRound.';
    END IF;
END//

CREATE TRIGGER TR_EquivalencyNoOverlapBeforeUpdate
BEFORE UPDATE ON Equivalency
FOR EACH ROW
BEGIN
    DECLARE v_OverlapCount INT DEFAULT 0;

    SELECT COUNT(*) INTO v_OverlapCount
      FROM Equivalency
     WHERE ClassID = NEW.ClassID
       AND EquipmentID = NEW.EquipmentID
       AND BaseRoundID = NEW.BaseRoundID
       AND NOT (ClassID = OLD.ClassID AND EquipmentID = OLD.EquipmentID AND BaseRoundID = OLD.BaseRoundID AND ValidFrom = OLD.ValidFrom)
       AND (NEW.ValidTo IS NULL OR ValidFrom <= NEW.ValidTo)
       AND (ValidTo IS NULL OR ValidTo >= NEW.ValidFrom);

    IF v_OverlapCount > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Equivalency date range overlaps with an existing rule for the same Class, Equipment, and BaseRound.';
    END IF;
END//

CREATE TRIGGER TR_ArrowDescendingOrderBeforeInsert
BEFORE INSERT ON Arrow
FOR EACH ROW
BEGIN
    DECLARE v_ViolationCount INT DEFAULT 0;

    SELECT COUNT(*) INTO v_ViolationCount
      FROM Arrow
     WHERE ArcheryEndID = NEW.ArcheryEndID
       AND (
           (ArrowNumber < NEW.ArrowNumber AND (ArrowValue < NEW.ArrowValue OR (ArrowValue = NEW.ArrowValue AND IsX = FALSE AND NEW.IsX = TRUE)))
           OR
           (ArrowNumber > NEW.ArrowNumber AND (ArrowValue > NEW.ArrowValue OR (ArrowValue = NEW.ArrowValue AND IsX = TRUE AND NEW.IsX = FALSE)))
       );

    IF v_ViolationCount > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Arrows within an end must be ordered from highest to lowest score (ArrowNumber 1 = highest).';
    END IF;
END//

CREATE TRIGGER TR_ArrowDescendingOrderBeforeUpdate
BEFORE UPDATE ON Arrow
FOR EACH ROW
BEGIN
    DECLARE v_ViolationCount INT DEFAULT 0;

    SELECT COUNT(*) INTO v_ViolationCount
      FROM Arrow
     WHERE ArcheryEndID = NEW.ArcheryEndID
       AND ArrowID != OLD.ArrowID
       AND (
           (ArrowNumber < NEW.ArrowNumber AND (ArrowValue < NEW.ArrowValue OR (ArrowValue = NEW.ArrowValue AND IsX = FALSE AND NEW.IsX = TRUE)))
           OR
           (ArrowNumber > NEW.ArrowNumber AND (ArrowValue > NEW.ArrowValue OR (ArrowValue = NEW.ArrowValue AND IsX = TRUE AND NEW.IsX = FALSE)))
       );

    IF v_ViolationCount > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Arrows within an end must be ordered from highest to lowest score (ArrowNumber 1 = highest).';
    END IF;
END//

DELIMITER ;

INSERT INTO Equipment (EquipmentName) VALUES ('Recurve'), ('Compound'), ('Longbow');

INSERT INTO Class (ClassName, Gender, MinAge, MaxAge) VALUES
  ('Senior Men', 'M', 18, NULL),
  ('Senior Women', 'F', 18, NULL),
  ('Under 18 Women', 'F', 0, 17);

INSERT INTO Round (RoundName) VALUES ('Practice 70m'), ('Club 3 Range');

INSERT INTO ArcheryRange (RoundID, RangeNumber, Distance, NumberOfEnds, FaceSize) VALUES
  (1, 1, 70, 6, '122cm'),
  (2, 1, 60, 5, '122cm'),
  (2, 2, 50, 5, '80cm'),
  (2, 3, 40, 5, '80cm');

INSERT INTO Archer (FirstName, LastName, Gender, DateOfBirth, DefaultEquipmentID) VALUES
  ('John', 'Smith', 'M', '1995-03-12', 1),
  ('Sara', 'Khan', 'F', '2010-06-01', 2),
  ('Ali', 'Hassan', 'M', '1988-11-30', 1);

INSERT INTO Competition (BaseRoundID, CompetitionName, CompetitionDate, IsChampionship)
VALUES (2, 'Spring Open', '2026-04-10', FALSE);

INSERT INTO Score (ArcherID, RoundID, EquipmentID, ClassID, CompetitionID, ScoreDateTime)
VALUES (1, 1, NULL, 1, NULL, '2026-05-01 10:00:00');
INSERT INTO ArcheryEnd (ScoreID, ArcheryRangeID, EndNumber) VALUES (1, 1, 1);
INSERT INTO Arrow (ArcheryEndID, ArrowNumber, ArrowValue, IsX) VALUES
  (1, 1, 10, TRUE), (1, 2, 10, FALSE), (1, 3, 9, FALSE),
  (1, 4, 9, FALSE), (1, 5, 8, FALSE), (1, 6, 7, FALSE);

INSERT INTO Score (ArcherID, RoundID, EquipmentID, ClassID, CompetitionID, ScoreDateTime)
VALUES (3, 2, NULL, 1, 1, '2026-04-10 09:00:00');
INSERT INTO ArcheryEnd (ScoreID, ArcheryRangeID, EndNumber) VALUES (2, 2, 1);
INSERT INTO Arrow (ArcheryEndID, ArrowNumber, ArrowValue, IsX) VALUES
  (2, 1, 9, FALSE), (2, 2, 9, FALSE), (2, 3, 8, FALSE),
  (2, 4, 8, FALSE), (2, 5, 7, FALSE), (2, 6, 6, FALSE);
UPDATE Score SET Status = 'APPROVED' WHERE ScoreID = 2;

CREATE OR REPLACE VIEW PublicArcherView AS
SELECT ArcherID, FirstName, LastName, Gender, DefaultEquipmentID
FROM Archer;

CREATE OR REPLACE VIEW ScoreTotalsView AS
SELECT s.ScoreID, s.ArcherID, s.RoundID, r.RoundName, s.CompetitionID,
       s.ScoreDateTime, s.Status, COALESCE(SUM(a.ArrowValue), 0) AS TotalScore
FROM Score s
JOIN Round r ON r.RoundID = s.RoundID
LEFT JOIN ArcheryEnd e ON e.ScoreID = s.ScoreID
LEFT JOIN Arrow a ON a.ArcheryEndID = e.ArcheryEndID
GROUP BY s.ScoreID, s.ArcherID, s.RoundID, r.RoundName, s.CompetitionID, s.ScoreDateTime, s.Status;

CREATE OR REPLACE VIEW CompetitionResultsView AS
SELECT c.CompetitionID, c.CompetitionName, c.CompetitionDate,
       a.ArcherID, a.FirstName, a.LastName, t.TotalScore
FROM Competition c
JOIN ScoreTotalsView t ON t.CompetitionID = c.CompetitionID
JOIN Archer a ON a.ArcherID = t.ArcherID
WHERE t.Status = 'APPROVED';

DROP PROCEDURE IF EXISTS sp_find_archer;
DROP PROCEDURE IF EXISTS sp_find_archer_vulnerable;
DROP PROCEDURE IF EXISTS sp_search_archer;
DROP PROCEDURE IF EXISTS sp_search_archer_vulnerable;
DROP PROCEDURE IF EXISTS sp_my_scores;
DROP PROCEDURE IF EXISTS sp_my_scores_vulnerable;
DROP PROCEDURE IF EXISTS sp_record_score;
DROP PROCEDURE IF EXISTS sp_record_end;
DROP PROCEDURE IF EXISTS sp_record_arrow;
DROP PROCEDURE IF EXISTS sp_set_score_status;

DELIMITER //

CREATE PROCEDURE sp_record_score(
    IN p_archer INT, IN p_round INT, IN p_equipment INT,
    IN p_class INT, IN p_competition INT, IN p_when DATETIME)
SQL SECURITY DEFINER
BEGIN
    INSERT INTO Score (ArcherID, RoundID, EquipmentID, ClassID, CompetitionID, ScoreDateTime, Status)
    VALUES (p_archer, p_round, p_equipment, p_class, p_competition, p_when, 'STAGED');
    SELECT LAST_INSERT_ID() AS ScoreID;
END//

CREATE PROCEDURE sp_record_end(IN p_score INT, IN p_range INT, IN p_end INT)
SQL SECURITY DEFINER
BEGIN
    INSERT INTO ArcheryEnd (ScoreID, ArcheryRangeID, EndNumber) VALUES (p_score, p_range, p_end);
    SELECT LAST_INSERT_ID() AS ArcheryEndID;
END//

CREATE PROCEDURE sp_record_arrow(IN p_end INT, IN p_number INT, IN p_value INT, IN p_isx BOOL)
SQL SECURITY DEFINER
BEGIN
    INSERT INTO Arrow (ArcheryEndID, ArrowNumber, ArrowValue, IsX)
    VALUES (p_end, p_number, p_value, p_isx);
END//

CREATE PROCEDURE sp_set_score_status(IN p_score INT, IN p_status VARCHAR(10))
SQL SECURITY DEFINER
BEGIN
    IF p_status IS NULL OR p_status NOT IN ('APPROVED', 'REJECTED') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Status must be APPROVED or REJECTED.';
    END IF;
    UPDATE Score SET Status = p_status WHERE ScoreID = p_score;
    IF ROW_COUNT() = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Score not found or status unchanged.';
    END IF;
END//

CREATE PROCEDURE sp_my_scores(IN p_archer INT, IN p_sort VARCHAR(10))
SQL SECURITY DEFINER
BEGIN
    DECLARE v_order VARCHAR(30);
    SET v_order = CASE p_sort
        WHEN 'round'  THEN 'RoundName'
        WHEN 'status' THEN 'Status'
        WHEN 'total'  THEN 'TotalScore DESC'
        ELSE 'ScoreDateTime DESC'
    END;
    SET @sql = CONCAT(
        'SELECT ScoreID, RoundName, ScoreDateTime, Status, TotalScore ',
        'FROM ScoreTotalsView WHERE ArcherID = ? ORDER BY ', v_order);
    SET @archer = p_archer;
    PREPARE stmt FROM @sql;
    EXECUTE stmt USING @archer;
    DEALLOCATE PREPARE stmt;
END//

CREATE PROCEDURE sp_search_archer(IN p_name VARCHAR(30))
SQL SECURITY DEFINER
BEGIN
    IF p_name IS NULL OR CHAR_LENGTH(TRIM(p_name)) = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Name is required.';
    END IF;
    IF p_name NOT REGEXP '^[[:alpha:] ''-]+$' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Name contains invalid characters.';
    END IF;
    SET @pattern = CONCAT(p_name, '%');
    PREPARE stmt FROM
        'SELECT ArcherID, FirstName, LastName FROM PublicArcherView WHERE LastName LIKE ? OR FirstName LIKE ?';
    EXECUTE stmt USING @pattern, @pattern;
    DEALLOCATE PREPARE stmt;
END//

CREATE PROCEDURE sp_search_archer_vulnerable(IN p_name VARCHAR(200))
SQL SECURITY DEFINER
BEGIN
    SET @sql = CONCAT(
        'SELECT ArcherID, FirstName, LastName FROM PublicArcherView WHERE LastName = ''',
        p_name, '''');
    PREPARE stmt FROM @sql;
    EXECUTE stmt;
    DEALLOCATE PREPARE stmt;
END//

CREATE PROCEDURE sp_my_scores_vulnerable(IN p_archer VARCHAR(100), IN p_sort VARCHAR(100))
SQL SECURITY DEFINER
BEGIN
    SET @sql = CONCAT(
        'SELECT ScoreID, ArcherID, RoundName, Status, TotalScore FROM ScoreTotalsView WHERE ArcherID = ',
        p_archer, ' ORDER BY ', p_sort);
    PREPARE stmt FROM @sql;
    EXECUTE stmt;
    DEALLOCATE PREPARE stmt;
END//

DELIMITER ;

DROP USER IF EXISTS 'archer_app'@'localhost';
DROP USER IF EXISTS 'recorder_app'@'localhost';
DROP USER IF EXISTS 'dba_archery'@'localhost';
DROP ROLE IF EXISTS 'archer_role', 'recorder_role', 'dba_role';

CREATE ROLE 'archer_role', 'recorder_role', 'dba_role';

GRANT SELECT ON archery_db.PublicArcherView       TO 'archer_role';
GRANT SELECT ON archery_db.ScoreTotalsView        TO 'archer_role';
GRANT SELECT ON archery_db.CompetitionResultsView TO 'archer_role';
GRANT SELECT ON archery_db.Equipment    TO 'archer_role';
GRANT SELECT ON archery_db.Class        TO 'archer_role';
GRANT SELECT ON archery_db.Round        TO 'archer_role';
GRANT SELECT ON archery_db.Competition  TO 'archer_role';
GRANT SELECT ON archery_db.ArcheryRange TO 'archer_role';
GRANT SELECT ON archery_db.Equivalency  TO 'archer_role';
GRANT EXECUTE ON PROCEDURE archery_db.sp_record_score  TO 'archer_role';
GRANT EXECUTE ON PROCEDURE archery_db.sp_record_end    TO 'archer_role';
GRANT EXECUTE ON PROCEDURE archery_db.sp_record_arrow  TO 'archer_role';
GRANT EXECUTE ON PROCEDURE archery_db.sp_my_scores     TO 'archer_role';
GRANT EXECUTE ON PROCEDURE archery_db.sp_search_archer TO 'archer_role';

GRANT SELECT ON archery_db.PublicArcherView       TO 'recorder_role';
GRANT SELECT ON archery_db.ScoreTotalsView        TO 'recorder_role';
GRANT SELECT ON archery_db.CompetitionResultsView TO 'recorder_role';
GRANT SELECT ON archery_db.Equipment    TO 'recorder_role';
GRANT SELECT ON archery_db.Class        TO 'recorder_role';
GRANT SELECT ON archery_db.Round        TO 'recorder_role';
GRANT SELECT ON archery_db.ArcheryRange TO 'recorder_role';
GRANT SELECT ON archery_db.Equivalency  TO 'recorder_role';
GRANT SELECT ON archery_db.Score        TO 'recorder_role';
GRANT SELECT ON archery_db.ArcheryEnd   TO 'recorder_role';
GRANT SELECT ON archery_db.Arrow        TO 'recorder_role';
GRANT SELECT, INSERT, UPDATE, DELETE ON archery_db.Competition TO 'recorder_role';
GRANT SELECT, INSERT, UPDATE ON archery_db.Archer TO 'recorder_role';
GRANT EXECUTE ON PROCEDURE archery_db.sp_set_score_status TO 'recorder_role';
GRANT EXECUTE ON PROCEDURE archery_db.sp_record_score     TO 'recorder_role';
GRANT EXECUTE ON PROCEDURE archery_db.sp_record_end       TO 'recorder_role';
GRANT EXECUTE ON PROCEDURE archery_db.sp_record_arrow     TO 'recorder_role';
GRANT EXECUTE ON PROCEDURE archery_db.sp_search_archer    TO 'recorder_role';

REVOKE DELETE ON archery_db.Competition FROM 'recorder_role';

GRANT ALL PRIVILEGES ON archery_db.* TO 'dba_role';

CREATE USER 'archer_app'@'localhost'   IDENTIFIED BY 'Archer_App_2026';
CREATE USER 'recorder_app'@'localhost' IDENTIFIED BY 'Recorder_App_2026';
CREATE USER 'dba_archery'@'localhost'  IDENTIFIED BY 'Dba_Archery_2026';

GRANT 'archer_role'   TO 'archer_app'@'localhost';
GRANT 'recorder_role' TO 'recorder_app'@'localhost';
GRANT 'dba_role'      TO 'dba_archery'@'localhost';

SET DEFAULT ROLE 'archer_role'   TO 'archer_app'@'localhost';
SET DEFAULT ROLE 'recorder_role' TO 'recorder_app'@'localhost';
SET DEFAULT ROLE 'dba_role'      TO 'dba_archery'@'localhost';
