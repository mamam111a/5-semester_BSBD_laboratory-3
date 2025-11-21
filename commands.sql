CREATE TABLE ref.Segment (
    id SERIAL PRIMARY KEY,
    emergency_call_id INT UNIQUE NOT NULL REFERENCES app.EmergencyCall(id),
    description VARCHAR(300)
);

GRANT SELECT ON ref.Segment TO app_reader;
GRANT ALL PRIVILEGES ON ref.Segment TO app_owner;
GRANT ALL PRIVILEGES ON ref.Segment TO ddl_admin;
GRANT INSERT, UPDATE, DELETE ON ref.Segment TO dml_admin;

TRUNCATE TABLE app.CallAssignment, app.EquipmentAssignment, app.EmergencyCall, app.Employee, app.Equipment, app.FireStation RESTART IDENTITY CASCADE;
ALTER TABLE app.EmergencyCall
ADD COLUMN segment_id INT UNIQUE NOT NULL REFERENCES ref.Segment(id);

ALTER TABLE app.CallAssignment
ADD COLUMN segment_id INT NOT NULL REFERENCES ref.Segment(id);

ALTER TABLE app.EquipmentAssignment
ADD COLUMN segment_id INT NOT NULL REFERENCES ref.Segment(id);

ALTER TABLE app.Equipment
ADD COLUMN segment_id INT NOT NULL REFERENCES ref.Segment(id);

ALTER TABLE app.Employee
ADD COLUMN segment_id INT NOT NULL REFERENCES ref.Segment(id);

ALTER TABLE app.FireStation
ADD COLUMN segment_id INT NOT NULL REFERENCES ref.Segment(id);



CREATE INDEX idx_emergencycall_segment_calltime
ON app.EmergencyCall(segment_id, call_time);
CREATE INDEX idx_callassignment_segment_callid
ON app.CallAssignment(segment_id, call_id);
CREATE INDEX idx_equipmentassignment_segment_callid
ON app.EquipmentAssignment(segment_id, call_id);
CREATE INDEX idx_equipment_segment_firestation
ON app.Equipment(segment_id, fire_station_id);
CREATE INDEX idx_employee_segment_firestation
ON app.Employee(segment_id, fire_station_id);
CREATE INDEX idx_firestation_segment_code
ON app.FireStation(segment_id, code);


ALTER TABLE app.EmergencyCall ENABLE ROW LEVEL SECURITY;
ALTER TABLE app.EmergencyCall FORCE ROW LEVEL SECURITY;
ALTER TABLE app.CallAssignment ENABLE ROW LEVEL SECURITY;
ALTER TABLE app.CallAssignment FORCE ROW LEVEL SECURITY;
ALTER TABLE app.EquipmentAssignment ENABLE ROW LEVEL SECURITY;
ALTER TABLE app.EquipmentAssignment FORCE ROW LEVEL SECURITY;
ALTER TABLE app.Equipment ENABLE ROW LEVEL SECURITY;
ALTER TABLE app.Equipment FORCE ROW LEVEL SECURITY;
ALTER TABLE app.Employee ENABLE ROW LEVEL SECURITY;
ALTER TABLE app.Employee FORCE ROW LEVEL SECURITY;
ALTER TABLE app.FireStation ENABLE ROW LEVEL SECURITY;
ALTER TABLE app.FireStation FORCE ROW LEVEL SECURITY;


CREATE TABLE ref.UserSegment (
    username VARCHAR(30) PRIMARY KEY,
    segment_id INT NOT NULL REFERENCES ref.Segment(id)
);
CREATE TABLE ref.RoleSegment (
    role_name TEXT PRIMARY KEY, 
    segment_id INT NOT NULL REFERENCES ref.Segment(id)
);


CREATE OR REPLACE FUNCTION get_user_segment(p_username TEXT) 
RETURNS INT
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    seg INT;
BEGIN
    SELECT segment_id INTO seg
    FROM ref.UserSegment
    WHERE username = p_username;

    IF seg IS NOT NULL THEN
        RETURN seg;
    END IF;
    SELECT segment_id INTO seg
    FROM ref.RoleSegment
    WHERE role_name = ANY (
        SELECT rolname
        FROM pg_roles
        WHERE pg_has_role(p_username, rolname, 'member')
    )
    LIMIT 1;

    IF seg IS NOT NULL THEN
        RETURN seg;
    END IF;

    RAISE EXCEPTION 'Сегмент не найден для пользователя %', p_username;
END;
$$;



-- EmergencyCall
CREATE POLICY emergencycall_select ON app.EmergencyCall
    FOR SELECT
    USING (segment_id = get_user_segment(current_user));

CREATE POLICY emergencycall_insert ON app.EmergencyCall
    FOR INSERT
    WITH CHECK (segment_id = get_user_segment(current_user));

CREATE POLICY emergencycall_update ON app.EmergencyCall
    FOR UPDATE
    USING (segment_id = get_user_segment())
    WITH CHECK (segment_id = get_user_segment(current_user));

CREATE POLICY emergencycall_delete ON app.EmergencyCall
    FOR DELETE
    USING (segment_id = get_user_segment(current_user));

-- CallAssignment
CREATE POLICY callassignment_select ON app.CallAssignment
    FOR SELECT
    USING (segment_id = get_user_segment(current_user));

CREATE POLICY callassignment_insert ON app.CallAssignment
    FOR INSERT
    WITH CHECK (segment_id = get_user_segment(current_user));

CREATE POLICY callassignment_update ON app.CallAssignment
    FOR UPDATE
    USING (segment_id = get_user_segment(current_user))
    WITH CHECK (segment_id = get_user_segment());

CREATE POLICY callassignment_delete ON app.CallAssignment
    FOR DELETE
    USING (segment_id = get_user_segment(current_user));

-- EquipmentAssignment
CREATE POLICY equipmentassignment_select ON app.EquipmentAssignment
    FOR SELECT
    USING (segment_id = get_user_segment(current_user));

CREATE POLICY equipmentassignment_insert ON app.EquipmentAssignment
    FOR INSERT
    WITH CHECK (segment_id = get_user_segment(current_user));

CREATE POLICY equipmentassignment_update ON app.EquipmentAssignment
    FOR UPDATE
    USING (segment_id = get_user_segment(current_user))
    WITH CHECK (segment_id = get_user_segment(current_user));

CREATE POLICY equipmentassignment_delete ON app.EquipmentAssignment
    FOR DELETE
    USING (segment_id = get_user_segment(current_user));

-- Equipment
CREATE POLICY equipment_select ON app.Equipment
    FOR SELECT
    USING (segment_id = get_user_segment(current_user));

CREATE POLICY equipment_insert ON app.Equipment
    FOR INSERT
    WITH CHECK (segment_id = get_user_segment(current_user));

CREATE POLICY equipment_update ON app.Equipment
    FOR UPDATE
    USING (segment_id = get_user_segment(current_user))
    WITH CHECK (segment_id = get_user_segment(current_user));

CREATE POLICY equipment_delete ON app.Equipment
    FOR DELETE
    USING (segment_id = get_user_segment(current_user));

-- Employee
CREATE POLICY employee_select ON app.Employee
    FOR SELECT
    USING (segment_id = get_user_segment(current_user));

CREATE POLICY employee_insert ON app.Employee
    FOR INSERT
    WITH CHECK (segment_id = get_user_segment(current_user));

CREATE POLICY employee_update ON app.Employee
    FOR UPDATE
    USING (segment_id = get_user_segment(current_user))
    WITH CHECK (segment_id = get_user_segment(current_user));

CREATE POLICY employee_delete ON app.Employee
    FOR DELETE
    USING (segment_id = get_user_segment(current_user));

-- FireStation
CREATE POLICY firestation_select ON app.FireStation
    FOR SELECT
    USING (segment_id = get_user_segment(current_user));

CREATE POLICY firestation_insert ON app.FireStation
    FOR INSERT
    WITH CHECK (segment_id = get_user_segment(current_user));

CREATE POLICY firestation_update ON app.FireStation
    FOR UPDATE
    USING (segment_id = get_user_segment(current_user))
    WITH CHECK (segment_id = get_user_segment(current_user));

CREATE POLICY firestation_delete ON app.FireStation
    FOR DELETE
    USING (segment_id = get_user_segment(current_user));

CREATE OR REPLACE FUNCTION set_session_ctx(p_segment_id INT, p_username TEXT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM ref.UserSegment
        WHERE username = p_username
        AND segment_id = p_segment_id
    ) THEN
        RETURN;
    END IF;

    IF EXISTS (
        SELECT 1
        FROM ref.RoleSegment
        WHERE role_name = ANY (
            SELECT rolname
            FROM pg_roles
            WHERE pg_has_role(p_username, rolname, 'member')
        )
        AND segment_id = p_segment_id
    ) THEN
        RETURN;
    END IF;

    RAISE EXCEPTION 'Пользователь % не имеет доступа к сегменту %', p_username, p_segment_id;
END;
$$;

CREATE USER user1 WITH PASSSWORD 'user1';
CREATE USER user2 WITH PASSSWORD 'user2';
INSERT INTO ref.Segment (emergency_call_id, description) VALUES
(1, 'Сегмент 1'),
(2, 'Сегмент 2'),
(3, 'Сегмент 3'),
(4, 'Сегмент 4'),
(5, 'Сегмент 5');

INSERT INTO ref.UserSegment(username, segment_id) VALUES
('user1', 1),
('user2', 2);

INSERT INTO ref.RoleSegment(role_name, segment_id) VALUES
('role1', 1),
('role2', 2);

GRANT SELECT ON ALL TABLES IN SCHEMA app TO user1;
GRANT SELECT ON ALL TABLES IN SCHEMA app TO user2;
GRANT INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA app TO user1;
GRANT INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA app TO user2;

SELECT * FROM app.EmergencyCall WHERE segment_id = 2;
SELECT * FROM app.EmergencyCall WHERE segment_id = 1;


INSERT INTO app.EmergencyCall (call_time, address, type_id, description, reported_by, segment_id)
VALUES ('2025-11-21 10:00', 'ул. Ленина, 10', 1, 'Пожар', 'Иванов', 1);
INSERT INTO app.EmergencyCall (call_time, address, type_id, description, reported_by, segment_id)
VALUES ('2025-11-21 10:00', 'ул. Ленина, 10', 1, 'Пожар', 'Иванов', 2);

UPDATE app.EmergencyCall 
SET description = 'Исправлено'
WHERE segment_id = 1;
UPDATE app.EmergencyCall 
SET description = 'Исправлено'
WHERE segment_id = 2;

SELECT set_session_ctx(1, current_user);
SELECT set_session_ctx(2, current_user);


INSERT INTO ref.Segment(id, emergency_call_id, description)
OVERRIDING SYSTEM VALUE
VALUES (0, NULL, 'Сегмент для аудитора');


CREATE USER auditor_user WITH PASSWORD 'auditor123';
GRANT auditor TO auditor_user;
GRANT SELECT ON ALL TABLES IN SCHEMA app TO auditor_user;
GRANT USAGE ON SCHEMA ref TO auditor_user;
GRANT SELECT ON ref.UserSegment TO auditor_user;
GRANT SELECT ON ref.RoleSegment TO auditor_user;