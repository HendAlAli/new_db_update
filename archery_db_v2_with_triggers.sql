-- ============================================================================
-- CLEANUP EXISTING OBJECTS
-- ============================================================================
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

-- ============================================================================
-- TABLE DEFINITIONS
-- ============================================================================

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
    -- FIX #1: Uncommented name constraint to prevent both FirstName and LastName from being NULL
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
    -- FIX #6: Made nullable so BEFORE INSERT trigger can populate Archer.DefaultEquipmentID when NULL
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
    -- FIX #2: Restricted FaceSize to PRD-approved sizes only ('122cm', '120cm', '80cm')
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
    -- ArrowNumber represents sorted rank (1 = highest to 6 = lowest)
    ArrowNumber TINYINT UNSIGNED NOT NULL,
    ArrowValue TINYINT UNSIGNED NOT NULL,
    IsX BOOL NOT NULL DEFAULT FALSE,
    CONSTRAINT FK_ArrowEnd FOREIGN KEY (ArcheryEndID) REFERENCES ArcheryEnd (ArcheryEndID) ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT UQ_ArrowNumberInEnd UNIQUE (ArcheryEndID, ArrowNumber),
    CONSTRAINT CK_ArrowValue CHECK (ArrowValue BETWEEN 0 AND 10),
    CONSTRAINT CK_ArrowNumber CHECK (ArrowNumber BETWEEN 1 AND 6),
    CONSTRAINT CK_ArrowXis10 CHECK ((IsX = TRUE AND ArrowValue = 10) OR IsX = FALSE)
);

-- ============================================================================
-- DROP EXISTING TRIGGERS
-- ============================================================================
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

-- ============================================================================
-- TRIGGERS: ArcheryRange
-- ============================================================================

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

-- ============================================================================
-- TRIGGERS: ArcheryEnd (INSERT & UPDATE)
-- ============================================================================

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

-- FIX #3: Matching BEFORE UPDATE trigger for range/round consistency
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

-- FIX #3: Matching BEFORE UPDATE trigger for EndNumber bounds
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

-- ============================================================================
-- TRIGGERS: Score (Equipment Fallback, Age/Gender Class, Competition Round, Practice Ends)
-- ============================================================================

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

    -- Fetch Archer details
    SELECT DefaultEquipmentID, Gender, DateOfBirth
      INTO v_DefaultEquipID, v_ArcherGender, v_ArcherDOB
      FROM Archer
     WHERE ArcherID = NEW.ArcherID;

    -- FIX #6: Populate EquipmentID from Archer.DefaultEquipmentID if NULL
    IF NEW.EquipmentID IS NULL THEN
        IF v_DefaultEquipID IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'EquipmentID is NULL and Archer has no DefaultEquipmentID set.';
        END IF;
        SET NEW.EquipmentID = v_DefaultEquipID;
    END IF;

    -- FIX #7: Validate Archer Gender and Age against Class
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

    -- FIX #8 & #13: Competition Round/Equivalency vs. Non-Competition 6-End Rule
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

    -- FIX #7: Validate Archer Gender and Age against Class on update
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

    -- FIX #8 & #13: Competition Round/Equivalency vs. Non-Competition 6-End Rule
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

-- ============================================================================
-- TRIGGERS: Equivalency (Prevent Overlapping Date Intervals)
-- ============================================================================

-- FIX #9: Reject overlapping [ValidFrom, ValidTo] intervals on INSERT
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

-- FIX #9: Reject overlapping [ValidFrom, ValidTo] intervals on UPDATE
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

-- ============================================================================
-- TRIGGERS: Arrow (Enforce Descending Score Order Highest-to-Lowest)
-- ============================================================================

-- FIX #11: Ensure ArrowNumber 1..6 reflects highest-to-lowest ArrowValue (and IsX tie-breaker)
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

-- ============================================================================
-- VIEWS & ROLE-BASED ACCESS CONTROL (FIX #10)
-- ============================================================================

-- Public view hiding sensitive PII (DateOfBirth)
CREATE VIEW PublicArcherView AS
SELECT
    ArcherID,
    FirstName,
    LastName,
    Gender,
    DefaultEquipmentID
FROM Archer;

-- Define MySQL Roles (MySQL 8.0+)
CREATE ROLE IF NOT EXISTS 'archer_role', 'recorder_role';

-- Archer privileges: Read-only on reference tables, public archer view, and scores; can insert staged scores/ends/arrows
GRANT SELECT ON PublicArcherView TO 'archer_role';
GRANT SELECT ON Equipment TO 'archer_role';
GRANT SELECT ON Class TO 'archer_role';
GRANT SELECT ON Round TO 'archer_role';
GRANT SELECT ON Competition TO 'archer_role';
GRANT SELECT ON ArcheryRange TO 'archer_role';
GRANT SELECT ON Equivalency TO 'archer_role';
GRANT SELECT, INSERT ON Score TO 'archer_role';
GRANT SELECT, INSERT ON ArcheryEnd TO 'archer_role';
GRANT SELECT, INSERT ON Arrow TO 'archer_role';

-- Recorder privileges: Full read/write/approval control across all tables
GRANT SELECT, INSERT, UPDATE, DELETE ON Equipment TO 'recorder_role';
GRANT SELECT, INSERT, UPDATE, DELETE ON Class TO 'recorder_role';
GRANT SELECT, INSERT, UPDATE, DELETE ON Round TO 'recorder_role';
GRANT SELECT, INSERT, UPDATE, DELETE ON Archer TO 'recorder_role';
GRANT SELECT, INSERT, UPDATE, DELETE ON Competition TO 'recorder_role';
GRANT SELECT, INSERT, UPDATE, DELETE ON Score TO 'recorder_role';
GRANT SELECT, INSERT, UPDATE, DELETE ON ArcheryRange TO 'recorder_role';
GRANT SELECT, INSERT, UPDATE, DELETE ON ArcheryEnd TO 'recorder_role';
GRANT SELECT, INSERT, UPDATE, DELETE ON Equivalency TO 'recorder_role';
GRANT SELECT, INSERT, UPDATE, DELETE ON Arrow TO 'recorder_role';