--
-- PostgreSQL database dump
--

\restrict keU2BNTkDfHiI4SwW2clwnncK2LdHDWwWthCCXLJebl5k3dnMek9uZxM8Hchf5X

-- Dumped from database version 18.0 (Ubuntu 18.0-1.pgdg24.04+3)
-- Dumped by pg_dump version 18.0 (Ubuntu 18.0-1.pgdg24.04+3)

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: app; Type: SCHEMA; Schema: -; Owner: postgres
--

CREATE SCHEMA app;


ALTER SCHEMA app OWNER TO postgres;

--
-- Name: audit; Type: SCHEMA; Schema: -; Owner: postgres
--

CREATE SCHEMA audit;


ALTER SCHEMA audit OWNER TO postgres;

--
-- Name: ref; Type: SCHEMA; Schema: -; Owner: postgres
--

CREATE SCHEMA ref;


ALTER SCHEMA ref OWNER TO postgres;

--
-- Name: stg; Type: SCHEMA; Schema: -; Owner: postgres
--

CREATE SCHEMA stg;


ALTER SCHEMA stg OWNER TO postgres;

--
-- Name: pgaudit; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS pgaudit WITH SCHEMA public;


--
-- Name: EXTENSION pgaudit; Type: COMMENT; Schema: -; Owner: 
--

COMMENT ON EXTENSION pgaudit IS 'provides auditing functionality';


--
-- Name: pgcrypto; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA public;


--
-- Name: EXTENSION pgcrypto; Type: COMMENT; Schema: -; Owner: 
--

COMMENT ON EXTENSION pgcrypto IS 'cryptographic functions';


--
-- Name: insert_emergency_call(timestamp without time zone, character varying, integer, character varying, character varying); Type: FUNCTION; Schema: app; Owner: postgres
--

CREATE FUNCTION app.insert_emergency_call(new_call_time timestamp without time zone, new_address character varying, new_type_id integer, new_description character varying, new_reported_by character varying) RETURNS text
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
DECLARE
    new_id INT;
    error_code INT := 0;
    error_text TEXT := NULL;
BEGIN
    IF new_call_time::date <> CURRENT_DATE THEN
        error_code := 1;
        error_text := format('Время вызова должно быть сегодняшним: %s', CURRENT_DATE);
    END IF;

    IF (error_code = 0) AND (new_address IS NULL OR new_address NOT LIKE '%Новосибирск%') THEN
        error_code := 2;
        error_text := 'Адрес должен быть в Новосибирске и не может быть пустым';
    END IF;

    IF (error_code = 0) AND NOT EXISTS (SELECT 1 FROM ref.IncidentType WHERE id = new_type_id) THEN
        error_code := 3;
        error_text := format('Тип инцидента с id=%s не существует', new_type_id);
    END IF;

    IF (error_code = 0) AND (new_reported_by IS NULL OR TRIM(new_reported_by) = '') THEN
        new_reported_by := 'Неизвестный заявитель';
    END IF;

    IF (error_code = 0) AND (new_description IS NULL OR TRIM(new_description) = '') THEN
        error_code := 5;
        error_text := 'Описание вызова не может быть пустым';
    END IF;

    IF error_code = 0 THEN
        INSERT INTO app.EmergencyCall(call_time, address, type_id, description, reported_by)
        VALUES (new_call_time, new_address, new_type_id, new_description, new_reported_by)
        RETURNING id INTO new_id;
    END IF;

    INSERT INTO audit.function_calls(function_name, caller_role, input_params, success)
    VALUES (
        'insert_emergency_call',
        current_role,
        json_build_object(
            'new_call_time', new_call_time,
            'new_address', new_address,
            'new_type_id', new_type_id,
            'new_description', new_description,
            'new_reported_by', new_reported_by,
            'error_code', error_code,
            'error_text', error_text
        ),
        (error_code = 0)
    );

    IF error_code = 0 THEN
    RETURN 'OK';
    ELSE
        RETURN error_text;
    END IF;
END;
$$;


ALTER FUNCTION app.insert_emergency_call(new_call_time timestamp without time zone, new_address character varying, new_type_id integer, new_description character varying, new_reported_by character varying) OWNER TO postgres;

--
-- Name: update_equipment(integer, character varying, character varying, character varying, date, integer); Type: FUNCTION; Schema: app; Owner: postgres
--

CREATE FUNCTION app.update_equipment(new_id integer, new_name character varying, new_type character varying, new_status character varying, new_last_maintenance date, new_fire_station_id integer) RETURNS text
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
DECLARE
    error_code INT := 0;
    error_text TEXT := NULL;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM app.Equipment WHERE id = new_id) THEN
        error_code := 1;
        error_text := format('Оборудование с id=%s не существует', new_id);
    END IF;

    IF error_code = 0 AND (new_name IS NULL OR TRIM(new_name) = '') THEN
        error_code := 2;
        error_text := 'Название оборудования не может быть пустым';
    END IF;

    IF error_code = 0 AND (new_type IS NULL OR TRIM(new_type) = '') THEN
        error_code := 3;
        error_text := 'Тип оборудования не может быть пустым';
    END IF;

    IF error_code = 0 AND new_status NOT IN ('Используется', 'Не используется') THEN
        error_code := 4;
        error_text := 'Статус оборудования должен быть "Используется" или "Не используется"';
    END IF;

    IF error_code = 0 AND new_last_maintenance IS NOT NULL AND new_last_maintenance > CURRENT_DATE THEN
        error_code := 5;
        error_text := 'Дата последнего обслуживания не может быть в будущем';
    END IF;

    IF error_code = 0 AND NOT EXISTS (SELECT 1 FROM app.FireStation WHERE id = new_fire_station_id) THEN
        error_code := 6;
        error_text := format('Станция с id=%s не существует', new_fire_station_id);
    END IF;

    IF error_code = 0 THEN
        UPDATE app.Equipment
        SET name = new_name,
            type = new_type,
            status = new_status,
            last_maintenance = new_last_maintenance,
            fire_station_id = new_fire_station_id
        WHERE id = new_id;
    END IF;

    INSERT INTO audit.function_calls(function_name, caller_role, input_params, success)
    VALUES (
        'update_equipment',
        current_role,
        json_build_object(
            'new_id', new_id,
            'new_name', new_name,
            'new_type', new_type,
            'new_status', new_status,
            'new_last_maintenance', new_last_maintenance,
            'new_fire_station_id', new_fire_station_id,
            'error_code', error_code,
            'error_text', error_text
        ),
        (error_code = 0)
    );

    IF error_code = 0 THEN
    RETURN 'OK';
    ELSE
        RETURN error_text;
    END IF;

END;
$$;


ALTER FUNCTION app.update_equipment(new_id integer, new_name character varying, new_type character varying, new_status character varying, new_last_maintenance date, new_fire_station_id integer) OWNER TO postgres;

--
-- Name: log_change(); Type: FUNCTION; Schema: audit; Owner: postgres
--

CREATE FUNCTION audit.log_change() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
DECLARE
    v_actor_id INT;
BEGIN
    SET LOCAL search_path = 'app, public';
    SELECT id INTO v_actor_id
    FROM app.Employee
    WHERE username = current_user;
    IF v_actor_id IS NULL THEN
        RAISE EXCEPTION 'Сотрудник для текущего пользователя не найден: %', current_user;
    END IF;
    INSERT INTO audit.EventLog(
        actor_id,
        target_table,
        target_id,
        action,
        details
    )
    VALUES (
        v_actor_id,              
        TG_TABLE_NAME,         
        COALESCE(NEW.id, OLD.id),  
        TG_OP,               
        'Автоматическая запись через триггер'
    );

    RETURN NEW;
END;
$$;


ALTER FUNCTION audit.log_change() OWNER TO postgres;

--
-- Name: login_audit(); Type: FUNCTION; Schema: audit; Owner: postgres
--

CREATE FUNCTION audit.login_audit() RETURNS event_trigger
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
BEGIN
    INSERT INTO audit.login_log (login_time, username, client_ip)
    VALUES (
        CURRENT_TIMESTAMP,
        session_user,
        inet_client_addr()
    );
EXCEPTION
    WHEN OTHERS THEN
        NULL;
END;
$$;


ALTER FUNCTION audit.login_audit() OWNER TO postgres;

--
-- Name: get_user_segment(); Type: FUNCTION; Schema: public; Owner: postgres
--

CREATE FUNCTION public.get_user_segment() RETURNS integer
    LANGUAGE plpgsql STABLE
    AS $$
DECLARE
    seg INT;
BEGIN
    SELECT segment_id INTO seg
    FROM ref.UserSegment
    WHERE username = current_user;

    IF seg IS NOT NULL THEN
        RETURN seg;
    END IF;
    SELECT segment_id INTO seg
    FROM ref.RoleSegment
    WHERE role_name = ANY (
        SELECT rolname 
        FROM pg_roles 
        WHERE pg_has_role(current_user, rolname, 'member')
    )
    LIMIT 1;

    IF seg IS NOT NULL THEN
        RETURN seg;
    END IF;
    RAISE EXCEPTION 'Сегмент не найден для пользователя %', current_user;

END;
$$;


ALTER FUNCTION public.get_user_segment() OWNER TO postgres;

--
-- Name: get_user_segment(text); Type: FUNCTION; Schema: public; Owner: postgres
--

CREATE FUNCTION public.get_user_segment(p_username text) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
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


ALTER FUNCTION public.get_user_segment(p_username text) OWNER TO postgres;

--
-- Name: set_session_ctx(integer); Type: FUNCTION; Schema: public; Owner: postgres
--

CREATE FUNCTION public.set_session_ctx(p_segment_id integer) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM ref.UserSegment
        WHERE username = current_user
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
            WHERE pg_has_role(current_user, rolname, 'member')
        )
        AND segment_id = p_segment_id
    ) THEN
        RETURN;
    END IF;
    RAISE EXCEPTION 'Пользователь % не имеет доступа к сегменту %', current_user, p_segment_id;
END;
$$;


ALTER FUNCTION public.set_session_ctx(p_segment_id integer) OWNER TO postgres;

--
-- Name: set_session_ctx(integer, text); Type: FUNCTION; Schema: public; Owner: postgres
--

CREATE FUNCTION public.set_session_ctx(p_segment_id integer, p_username text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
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


ALTER FUNCTION public.set_session_ctx(p_segment_id integer, p_username text) OWNER TO postgres;

--
-- Name: set_session_ctx_for_user(integer, text); Type: FUNCTION; Schema: public; Owner: postgres
--

CREATE FUNCTION public.set_session_ctx_for_user(p_segment_id integer, p_username text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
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


ALTER FUNCTION public.set_session_ctx_for_user(p_segment_id integer, p_username text) OWNER TO postgres;

SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: callassignment; Type: TABLE; Schema: app; Owner: postgres
--

CREATE TABLE app.callassignment (
    call_id integer NOT NULL,
    employee_id integer NOT NULL,
    segment_id integer NOT NULL
);

ALTER TABLE ONLY app.callassignment FORCE ROW LEVEL SECURITY;


ALTER TABLE app.callassignment OWNER TO postgres;

--
-- Name: emergencycall; Type: TABLE; Schema: app; Owner: postgres
--

CREATE TABLE app.emergencycall (
    id integer NOT NULL,
    call_time timestamp without time zone NOT NULL,
    address character varying(100) NOT NULL,
    type_id integer NOT NULL,
    description character varying(300),
    reported_by character varying(100),
    segment_id integer NOT NULL,
    CONSTRAINT check_call_time_not_future CHECK ((call_time <= CURRENT_TIMESTAMP))
);

ALTER TABLE ONLY app.emergencycall FORCE ROW LEVEL SECURITY;


ALTER TABLE app.emergencycall OWNER TO postgres;

--
-- Name: emergencycall_id_seq; Type: SEQUENCE; Schema: app; Owner: postgres
--

CREATE SEQUENCE app.emergencycall_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER SEQUENCE app.emergencycall_id_seq OWNER TO postgres;

--
-- Name: emergencycall_id_seq; Type: SEQUENCE OWNED BY; Schema: app; Owner: postgres
--

ALTER SEQUENCE app.emergencycall_id_seq OWNED BY app.emergencycall.id;


--
-- Name: employee; Type: TABLE; Schema: app; Owner: postgres
--

CREATE TABLE app.employee (
    id integer NOT NULL,
    first_name character varying(50) NOT NULL,
    last_name character varying(50) NOT NULL,
    middle_name character varying(50),
    phone_number character varying(20) NOT NULL,
    email character varying(100) NOT NULL,
    post character varying(50) NOT NULL,
    hire_date date NOT NULL,
    fire_station_id integer NOT NULL,
    segment_id integer NOT NULL
);

ALTER TABLE ONLY app.employee FORCE ROW LEVEL SECURITY;


ALTER TABLE app.employee OWNER TO postgres;

--
-- Name: employee_id_seq; Type: SEQUENCE; Schema: app; Owner: postgres
--

CREATE SEQUENCE app.employee_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER SEQUENCE app.employee_id_seq OWNER TO postgres;

--
-- Name: employee_id_seq; Type: SEQUENCE OWNED BY; Schema: app; Owner: postgres
--

ALTER SEQUENCE app.employee_id_seq OWNED BY app.employee.id;


--
-- Name: equipment; Type: TABLE; Schema: app; Owner: postgres
--

CREATE TABLE app.equipment (
    id integer NOT NULL,
    name character varying(100) NOT NULL,
    type character varying(50) NOT NULL,
    status character varying(15) NOT NULL,
    last_maintenance date,
    fire_station_id integer NOT NULL,
    segment_id integer NOT NULL,
    CONSTRAINT equipment_status_check CHECK (((status)::text = ANY (ARRAY[('Используется'::character varying)::text, ('Не используется'::character varying)::text])))
);

ALTER TABLE ONLY app.equipment FORCE ROW LEVEL SECURITY;


ALTER TABLE app.equipment OWNER TO postgres;

--
-- Name: equipment_id_seq; Type: SEQUENCE; Schema: app; Owner: postgres
--

CREATE SEQUENCE app.equipment_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER SEQUENCE app.equipment_id_seq OWNER TO postgres;

--
-- Name: equipment_id_seq; Type: SEQUENCE OWNED BY; Schema: app; Owner: postgres
--

ALTER SEQUENCE app.equipment_id_seq OWNED BY app.equipment.id;


--
-- Name: equipmentassignment; Type: TABLE; Schema: app; Owner: postgres
--

CREATE TABLE app.equipmentassignment (
    call_id integer NOT NULL,
    equipment_id integer NOT NULL,
    segment_id integer NOT NULL
);

ALTER TABLE ONLY app.equipmentassignment FORCE ROW LEVEL SECURITY;


ALTER TABLE app.equipmentassignment OWNER TO postgres;

--
-- Name: firestation; Type: TABLE; Schema: app; Owner: postgres
--

CREATE TABLE app.firestation (
    id integer NOT NULL,
    code character varying(10) NOT NULL,
    address character varying(200) NOT NULL,
    phone_number character varying(20) NOT NULL,
    segment_id integer NOT NULL
);

ALTER TABLE ONLY app.firestation FORCE ROW LEVEL SECURITY;


ALTER TABLE app.firestation OWNER TO postgres;

--
-- Name: firestation_id_seq; Type: SEQUENCE; Schema: app; Owner: postgres
--

CREATE SEQUENCE app.firestation_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER SEQUENCE app.firestation_id_seq OWNER TO postgres;

--
-- Name: firestation_id_seq; Type: SEQUENCE OWNED BY; Schema: app; Owner: postgres
--

ALTER SEQUENCE app.firestation_id_seq OWNED BY app.firestation.id;


--
-- Name: eventlog; Type: TABLE; Schema: audit; Owner: postgres
--

CREATE TABLE audit.eventlog (
    id integer NOT NULL,
    event_time timestamp without time zone DEFAULT now() NOT NULL,
    actor_id integer NOT NULL,
    target_table character varying(50) NOT NULL,
    target_id integer NOT NULL,
    action character varying(100) NOT NULL,
    details character varying(300)
);


ALTER TABLE audit.eventlog OWNER TO postgres;

--
-- Name: eventlog_id_seq; Type: SEQUENCE; Schema: audit; Owner: postgres
--

CREATE SEQUENCE audit.eventlog_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER SEQUENCE audit.eventlog_id_seq OWNER TO postgres;

--
-- Name: eventlog_id_seq; Type: SEQUENCE OWNED BY; Schema: audit; Owner: postgres
--

ALTER SEQUENCE audit.eventlog_id_seq OWNED BY audit.eventlog.id;


--
-- Name: function_calls; Type: TABLE; Schema: audit; Owner: postgres
--

CREATE TABLE audit.function_calls (
    id integer NOT NULL,
    call_time timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    function_name character varying NOT NULL,
    caller_role character varying NOT NULL,
    input_params json NOT NULL,
    success boolean NOT NULL
);


ALTER TABLE audit.function_calls OWNER TO postgres;

--
-- Name: function_calls_id_seq; Type: SEQUENCE; Schema: audit; Owner: postgres
--

CREATE SEQUENCE audit.function_calls_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER SEQUENCE audit.function_calls_id_seq OWNER TO postgres;

--
-- Name: function_calls_id_seq; Type: SEQUENCE OWNED BY; Schema: audit; Owner: postgres
--

ALTER SEQUENCE audit.function_calls_id_seq OWNED BY audit.function_calls.id;


--
-- Name: login_log; Type: TABLE; Schema: audit; Owner: postgres
--

CREATE TABLE audit.login_log (
    login_time timestamp without time zone DEFAULT now(),
    username text NOT NULL,
    client_ip inet
);


ALTER TABLE audit.login_log OWNER TO postgres;

--
-- Name: incidenttype; Type: TABLE; Schema: ref; Owner: postgres
--

CREATE TABLE ref.incidenttype (
    id integer NOT NULL,
    name character varying(50) NOT NULL,
    description character varying(300)
);


ALTER TABLE ref.incidenttype OWNER TO postgres;

--
-- Name: incidenttype_id_seq; Type: SEQUENCE; Schema: ref; Owner: postgres
--

CREATE SEQUENCE ref.incidenttype_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER SEQUENCE ref.incidenttype_id_seq OWNER TO postgres;

--
-- Name: incidenttype_id_seq; Type: SEQUENCE OWNED BY; Schema: ref; Owner: postgres
--

ALTER SEQUENCE ref.incidenttype_id_seq OWNED BY ref.incidenttype.id;


--
-- Name: responseplan; Type: TABLE; Schema: ref; Owner: postgres
--

CREATE TABLE ref.responseplan (
    id integer NOT NULL,
    plan_name character varying(100) NOT NULL,
    incident_type_id integer NOT NULL,
    description character varying(300) NOT NULL,
    last_updated timestamp without time zone
);


ALTER TABLE ref.responseplan OWNER TO postgres;

--
-- Name: responseplan_id_seq; Type: SEQUENCE; Schema: ref; Owner: postgres
--

CREATE SEQUENCE ref.responseplan_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER SEQUENCE ref.responseplan_id_seq OWNER TO postgres;

--
-- Name: responseplan_id_seq; Type: SEQUENCE OWNED BY; Schema: ref; Owner: postgres
--

ALTER SEQUENCE ref.responseplan_id_seq OWNED BY ref.responseplan.id;


--
-- Name: rolesegment; Type: TABLE; Schema: ref; Owner: postgres
--

CREATE TABLE ref.rolesegment (
    role_name text NOT NULL,
    segment_id integer NOT NULL
);


ALTER TABLE ref.rolesegment OWNER TO postgres;

--
-- Name: segment; Type: TABLE; Schema: ref; Owner: postgres
--

CREATE TABLE ref.segment (
    id integer NOT NULL,
    emergency_call_id integer,
    description character varying(300)
);


ALTER TABLE ref.segment OWNER TO postgres;

--
-- Name: segment_id_seq; Type: SEQUENCE; Schema: ref; Owner: postgres
--

CREATE SEQUENCE ref.segment_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER SEQUENCE ref.segment_id_seq OWNER TO postgres;

--
-- Name: segment_id_seq; Type: SEQUENCE OWNED BY; Schema: ref; Owner: postgres
--

ALTER SEQUENCE ref.segment_id_seq OWNED BY ref.segment.id;


--
-- Name: usersegment; Type: TABLE; Schema: ref; Owner: postgres
--

CREATE TABLE ref.usersegment (
    username character varying(30) NOT NULL,
    segment_id integer NOT NULL
);


ALTER TABLE ref.usersegment OWNER TO postgres;

--
-- Name: emergencycall id; Type: DEFAULT; Schema: app; Owner: postgres
--

ALTER TABLE ONLY app.emergencycall ALTER COLUMN id SET DEFAULT nextval('app.emergencycall_id_seq'::regclass);


--
-- Name: employee id; Type: DEFAULT; Schema: app; Owner: postgres
--

ALTER TABLE ONLY app.employee ALTER COLUMN id SET DEFAULT nextval('app.employee_id_seq'::regclass);


--
-- Name: equipment id; Type: DEFAULT; Schema: app; Owner: postgres
--

ALTER TABLE ONLY app.equipment ALTER COLUMN id SET DEFAULT nextval('app.equipment_id_seq'::regclass);


--
-- Name: firestation id; Type: DEFAULT; Schema: app; Owner: postgres
--

ALTER TABLE ONLY app.firestation ALTER COLUMN id SET DEFAULT nextval('app.firestation_id_seq'::regclass);


--
-- Name: eventlog id; Type: DEFAULT; Schema: audit; Owner: postgres
--

ALTER TABLE ONLY audit.eventlog ALTER COLUMN id SET DEFAULT nextval('audit.eventlog_id_seq'::regclass);


--
-- Name: function_calls id; Type: DEFAULT; Schema: audit; Owner: postgres
--

ALTER TABLE ONLY audit.function_calls ALTER COLUMN id SET DEFAULT nextval('audit.function_calls_id_seq'::regclass);


--
-- Name: incidenttype id; Type: DEFAULT; Schema: ref; Owner: postgres
--

ALTER TABLE ONLY ref.incidenttype ALTER COLUMN id SET DEFAULT nextval('ref.incidenttype_id_seq'::regclass);


--
-- Name: responseplan id; Type: DEFAULT; Schema: ref; Owner: postgres
--

ALTER TABLE ONLY ref.responseplan ALTER COLUMN id SET DEFAULT nextval('ref.responseplan_id_seq'::regclass);


--
-- Name: segment id; Type: DEFAULT; Schema: ref; Owner: postgres
--

ALTER TABLE ONLY ref.segment ALTER COLUMN id SET DEFAULT nextval('ref.segment_id_seq'::regclass);


--
-- Data for Name: callassignment; Type: TABLE DATA; Schema: app; Owner: postgres
--

COPY app.callassignment (call_id, employee_id, segment_id) FROM stdin;
1	1	1
1	2	1
2	3	2
2	4	2
3	5	1
3	6	2
4	7	1
4	8	2
5	9	1
5	10	2
\.


--
-- Data for Name: emergencycall; Type: TABLE DATA; Schema: app; Owner: postgres
--

COPY app.emergencycall (id, call_time, address, type_id, description, reported_by, segment_id) FROM stdin;
1	2025-10-01 08:00:00	ул. Ленина, 15	1	Временно закрыт	Иван Иванов	1
2	2025-10-01 09:00:00	ул. Пушкина, 7	2	Временно закрыт	Пётр Петров	1
5	2025-10-01 12:00:00	ул. Пушкина, 9	5	Временно закрыт	Дмитрий Дмитриев	1
7	2025-10-01 14:00:00	ул. Ленина, 18	7	Временно закрыт	Владимир Владимиров	1
9	2025-10-01 16:00:00	пр. Мира, 24	9	Временно закрыт	Михаил Михайлов	1
3	2025-10-01 10:00:00	пр. Мира, 20	3	Временно закрыт	Сергей Сергеев	2
4	2025-10-01 11:00:00	ул. Ленина, 12	4	Временно закрыт	Алексей Алексеев	2
6	2025-10-01 13:00:00	пр. Мира, 22	6	Временно закрыт	Николай Николаев	2
8	2025-10-01 15:00:00	ул. Пушкина, 11	8	Временно закрыт	Евгений Евгеньев	2
10	2025-10-01 17:00:00	ул. Ленина, 20	10	Временно закрыт	Анатолий Анатольев	2
\.


--
-- Data for Name: employee; Type: TABLE DATA; Schema: app; Owner: postgres
--

COPY app.employee (id, first_name, last_name, middle_name, phone_number, email, post, hire_date, fire_station_id, segment_id) FROM stdin;
1	Иван	Иванов	Иванович	+7 900 111-11-11	ivanov@example.com	Пожарный	2015-05-10	1	1
2	Пётр	Петров	Петрович	+7 900 222-22-22	petrov@example.com	Пожарный	2016-03-15	1	1
3	Сергей	Сергеев	\N	+7 900 333-33-33	sergeev@example.com	Диспетчер	2017-07-20	3	2
4	Алексей	Алексеев	Алексеевич	+7 900 444-44-44	alekseev@example.com	Пожарный	2018-01-12	3	2
5	Дмитрий	Дмитриев	Дмитриевич	+7 900 555-55-55	dmitriev@example.com	Диспетчер	2019-09-09	5	1
6	Николай	Николаев	\N	+7 900 666-66-66	nikolaev@example.com	Пожарный	2020-02-20	6	2
7	Владимир	Владимиров	Владимирович	+7 900 777-77-77	vladimirov@example.com	Пожарный	2014-12-12	7	1
8	Евгений	Евгеньев	\N	+7 900 888-88-88	evgenev@example.com	Диспетчер	2013-06-06	8	2
9	Михаил	Михайлов	Михайлович	+7 900 999-99-99	mikhailov@example.com	Пожарный	2012-08-08	9	1
10	Анатолий	Анатольев	\N	+7 900 101-01-01	anatolyev@example.com	Пожарный	2011-11-11	10	2
\.


--
-- Data for Name: equipment; Type: TABLE DATA; Schema: app; Owner: postgres
--

COPY app.equipment (id, name, type, status, last_maintenance, fire_station_id, segment_id) FROM stdin;
1	Пожарная машина 1	Техника	Используется	2024-01-10	1	1
2	Пожарная машина 2	Техника	Не используется	2024-02-10	1	1
3	Рукав 1	Инвентарь	Используется	2024-01-15	2	1
4	Рукав 2	Инвентарь	Используется	2024-01-20	2	2
5	Насос 1	Техника	Используется	2024-03-01	3	2
6	Насос 2	Техника	Не используется	2024-03-05	3	2
7	Щит пожарного	Экипировка	Используется	2024-02-28	1	1
8	Шлем	Экипировка	Используется	2024-02-25	2	2
9	Костюм	Экипировка	Используется	2024-02-26	3	2
10	Аптечка	Экипировка	Используется	2024-03-01	1	1
\.


--
-- Data for Name: equipmentassignment; Type: TABLE DATA; Schema: app; Owner: postgres
--

COPY app.equipmentassignment (call_id, equipment_id, segment_id) FROM stdin;
1	1	1
1	7	1
2	2	1
2	8	2
3	3	1
3	4	2
4	5	1
4	6	2
5	9	1
5	10	2
\.


--
-- Data for Name: firestation; Type: TABLE DATA; Schema: app; Owner: postgres
--

COPY app.firestation (id, code, address, phone_number, segment_id) FROM stdin;
1	FS01	ул. Ленина, 10	+7 495 111-11-11	1
2	FS02	ул. Пушкина, 5	+7 495 222-22-22	1
3	FS03	пр. Мира, 12	+7 495 333-33-33	2
4	FS04	ул. Гагарина, 8	+7 495 444-44-44	2
5	FS05	ул. Чехова, 15	+7 495 555-55-55	1
6	FS06	пр. Славы, 20	+7 495 666-66-66	2
7	FS07	ул. Победы, 7	+7 495 777-77-77	1
8	FS08	ул. Кутузова, 3	+7 495 888-88-88	2
9	FS09	пр. Ломоносова, 14	+7 495 999-99-99	1
10	FS10	ул. Толстого, 11	+7 495 101-01-01	2
\.


--
-- Data for Name: eventlog; Type: TABLE DATA; Schema: audit; Owner: postgres
--

COPY audit.eventlog (id, event_time, actor_id, target_table, target_id, action, details) FROM stdin;
1	2025-11-21 23:02:44.298711	1	EmergencyCall	1	Создание вызова	Первый тестовый вызов
2	2025-11-21 23:02:44.298711	2	EmergencyCall	2	Создание вызова	Второй тестовый вызов
3	2025-11-21 23:02:44.298711	3	Employee	3	Обновление данных	Обновлен телефон
4	2025-11-21 23:02:44.298711	4	Equipment	4	Проверка	Проверка состояния оборудования
5	2025-11-21 23:02:44.298711	5	ResponsePlan	5	Редактирование	Изменён план реагирования
6	2025-11-21 23:02:44.298711	6	IncidentType	6	Создание	Добавлен новый тип инцидента
7	2025-11-21 23:02:44.298711	7	EmergencyCall	7	Закрытие вызова	Вызов обработан
8	2025-11-21 23:02:44.298711	8	CallAssignment	8	Назначение	Сотрудник назначен на вызов
9	2025-11-21 23:02:44.298711	9	EquipmentAssignment	9	Назначение	Оборудование назначено
10	2025-11-21 23:02:44.298711	10	FireStation	1	Обновление	Изменён адрес станции
\.


--
-- Data for Name: function_calls; Type: TABLE DATA; Schema: audit; Owner: postgres
--

COPY audit.function_calls (id, call_time, function_name, caller_role, input_params, success) FROM stdin;
1	2025-11-06 04:25:31.509001	insert_emergency_call	postgres	{"new_call_time" : "2025-11-06T04:25:31.509001", "new_address" : "Новосибирск, Ленина 10", "new_type_id" : 1, "new_description" : "Тестовый вызов 1", "new_reported_by" : "Иванов", "error_code" : 0, "error_text" : null}	t
2	2025-11-06 04:25:31.5113	insert_emergency_call	postgres	{"new_call_time" : "2025-11-05T04:25:31.5113", "new_address" : "Новосибирск, Ленина 10", "new_type_id" : 1, "new_description" : "Тестовый вызов 2", "new_reported_by" : "Иванов", "error_code" : 1, "error_text" : "Время вызова должно быть сегодняшним: 2025-11-06"}	f
3	2025-11-06 04:25:31.512475	insert_emergency_call	postgres	{"new_call_time" : "2025-11-06T04:25:31.512475", "new_address" : "Москва, Красная площадь", "new_type_id" : 1, "new_description" : "Тестовый вызов 3", "new_reported_by" : "Иванов", "error_code" : 2, "error_text" : "Адрес должен быть в Новосибирске и не может быть пустым"}	f
4	2025-11-06 04:25:31.513507	insert_emergency_call	postgres	{"new_call_time" : "2025-11-06T04:25:31.513507", "new_address" : "Новосибирск, Ленина 20", "new_type_id" : 9999, "new_description" : "Тестовый вызов 4", "new_reported_by" : "Иванов", "error_code" : 3, "error_text" : "Тип инцидента с id=9999 не существует"}	f
5	2025-11-06 04:25:31.514553	insert_emergency_call	postgres	{"new_call_time" : "2025-11-06T04:25:31.514553", "new_address" : "Новосибирск, Ленина 10", "new_type_id" : 1, "new_description" : "", "new_reported_by" : "Неизвестный заявитель", "error_code" : 5, "error_text" : "Описание вызова не может быть пустым"}	f
6	2025-11-06 04:25:31.515624	update_equipment	postgres	{"new_id" : 1, "new_name" : "Новый насос 1", "new_type" : "Насос", "new_status" : "Используется", "new_last_maintenance" : "2025-11-06", "new_fire_station_id" : 1, "error_code" : 0, "error_text" : null}	t
7	2025-11-06 04:25:31.517334	update_equipment	postgres	{"new_id" : 9999, "new_name" : "Новый насос 2", "new_type" : "Насос", "new_status" : "Используется", "new_last_maintenance" : "2025-11-06", "new_fire_station_id" : 1, "error_code" : 1, "error_text" : "Оборудование с id=9999 не существует"}	f
8	2025-11-06 04:25:31.518404	update_equipment	postgres	{"new_id" : 1, "new_name" : "", "new_type" : "Насос", "new_status" : "Используется", "new_last_maintenance" : "2025-11-06", "new_fire_station_id" : 1, "error_code" : 2, "error_text" : "Название оборудования не может быть пустым"}	f
9	2025-11-06 04:25:31.519314	update_equipment	postgres	{"new_id" : 1, "new_name" : "Новый насос 3", "new_type" : "Насос", "new_status" : "Неизвестно", "new_last_maintenance" : "2025-11-06", "new_fire_station_id" : 1, "error_code" : 4, "error_text" : "Статус оборудования должен быть \\"Используется\\" или \\"Не используется\\""}	f
10	2025-11-06 04:25:31.520149	update_equipment	postgres	{"new_id" : 1, "new_name" : "Новый насос 4", "new_type" : "Насос", "new_status" : "Используется", "new_last_maintenance" : "2025-11-07", "new_fire_station_id" : 1, "error_code" : 5, "error_text" : "Дата последнего обслуживания не может быть в будущем"}	f
\.


--
-- Data for Name: login_log; Type: TABLE DATA; Schema: audit; Owner: postgres
--

COPY audit.login_log (login_time, username, client_ip) FROM stdin;
2025-10-24 23:12:42.076266	auditor	127.0.0.1
2025-10-24 23:12:50.241618	postgres	127.0.0.1
2025-10-24 23:12:53.402235	postgres	127.0.0.1
2025-10-24 23:13:08.570753	app_reader	127.0.0.1
2025-10-24 23:13:13.996751	app_writer	127.0.0.1
2025-10-24 23:13:20.185647	app_owner	127.0.0.1
2025-10-24 23:13:27.036593	ddl_admin	127.0.0.1
2025-10-24 23:13:32.03405	dml_admin	127.0.0.1
2025-10-24 23:13:41.187217	security_admin	127.0.0.1
2025-10-24 23:14:23.857488	postgres	127.0.0.1
2025-10-24 23:14:25.799577	postgres	127.0.0.1
2025-10-24 23:28:35.877695	postgres	127.0.0.1
2025-10-24 23:28:50.757818	postgres	\N
2025-10-24 23:32:46.356827	postgres	\N
2025-10-24 23:34:01.604092	postgres	127.0.0.1
2025-10-24 23:35:04.403215	postgres	127.0.0.1
2025-10-24 23:35:05.575978	postgres	127.0.0.1
2025-10-24 23:35:06.34956	postgres	127.0.0.1
2025-10-24 23:35:07.09204	postgres	127.0.0.1
2025-10-24 23:35:27.471351	postgres	\N
2025-10-24 23:35:38.559989	postgres	127.0.0.1
2025-10-24 23:36:06.776858	postgres	127.0.0.1
2025-10-24 23:36:07.407399	postgres	127.0.0.1
2025-10-25 00:02:54.429878	postgres	127.0.0.1
2025-10-25 00:14:04.186073	postgres	127.0.0.1
2025-10-25 00:14:04.185857	postgres	127.0.0.1
2025-11-05 16:28:54.423177	postgres	127.0.0.1
2025-11-05 16:31:35.732781	postgres	127.0.0.1
2025-11-05 16:31:45.733645	postgres	127.0.0.1
2025-11-05 20:45:33.998237	postgres	\N
2025-11-05 22:30:34.581621	postgres	\N
2025-11-05 22:33:33.012355	postgres	\N
2025-11-05 22:36:16.90204	postgres	\N
2025-11-05 22:40:32.333333	postgres	\N
2025-11-05 22:43:37.443079	postgres	127.0.0.1
2025-11-05 22:43:50.929378	postgres	127.0.0.1
2025-11-05 22:44:54.449886	postgres	127.0.0.1
2025-11-05 22:53:12.386758	postgres	\N
2025-11-05 22:56:58.19219	postgres	\N
2025-11-05 23:27:42.875976	postgres	\N
2025-11-05 23:30:14.508301	postgres	\N
2025-11-05 23:31:57.093766	postgres	127.0.0.1
2025-11-05 23:32:00.059585	postgres	127.0.0.1
2025-11-05 23:32:28.128759	postgres	127.0.0.1
2025-11-05 23:32:41.899238	postgres	127.0.0.1
2025-11-05 23:33:12.084984	postgres	127.0.0.1
2025-11-05 23:36:15.516756	postgres	\N
2025-11-05 23:36:51.544056	postgres	\N
2025-11-06 00:32:12.645561	postgres	\N
2025-11-06 00:38:07.55278	postgres	\N
2025-11-06 00:39:07.8878	postgres	127.0.0.1
2025-11-06 00:39:34.834395	postgres	\N
2025-11-06 00:39:45.485409	postgres	\N
2025-11-06 00:39:57.365853	postgres	\N
2025-11-06 00:40:11.316353	postgres	127.0.0.1
2025-11-06 00:41:45.23109	postgres	127.0.0.1
2025-11-06 00:41:47.969502	postgres	127.0.0.1
2025-11-06 00:42:02.616163	postgres	127.0.0.1
2025-11-06 00:42:07.428937	postgres	127.0.0.1
2025-11-06 00:42:16.414392	postgres	\N
2025-11-06 00:42:21.891641	postgres	127.0.0.1
2025-11-06 00:42:27.989848	postgres	127.0.0.1
2025-11-06 00:42:35.431718	postgres	127.0.0.1
2025-11-06 00:43:44.862217	postgres	\N
2025-11-06 00:43:52.89899	postgres	127.0.0.1
2025-11-06 00:47:35.776659	postgres	\N
2025-11-06 00:47:42.347156	postgres	127.0.0.1
2025-11-06 00:50:30.10072	postgres	\N
2025-11-06 00:50:40.498046	postgres	127.0.0.1
2025-11-06 00:51:27.95222	postgres	127.0.0.1
2025-11-06 00:51:28.477415	postgres	127.0.0.1
2025-11-06 02:44:19.118392	postgres	127.0.0.1
2025-11-06 02:44:19.11905	postgres	127.0.0.1
2025-11-06 02:44:23.272227	postgres	127.0.0.1
2025-11-06 02:50:49.2416	postgres	127.0.0.1
2025-11-06 02:50:49.241777	postgres	127.0.0.1
2025-11-06 02:50:57.872069	postgres	127.0.0.1
2025-11-06 02:52:38.811104	postgres	127.0.0.1
2025-11-06 02:52:43.014865	postgres	127.0.0.1
2025-11-06 02:53:05.545275	postgres	127.0.0.1
2025-11-06 02:53:09.620289	postgres	127.0.0.1
2025-11-06 02:55:19.579624	postgres	\N
2025-11-06 02:55:24.302886	postgres	127.0.0.1
2025-11-06 02:56:39.902078	postgres	127.0.0.1
2025-11-06 02:57:03.397263	postgres	127.0.0.1
2025-11-06 02:59:08.060465	postgres	127.0.0.1
2025-11-06 02:59:08.699195	postgres	127.0.0.1
2025-11-06 02:59:19.598561	postgres	\N
2025-11-06 02:59:24.907902	postgres	127.0.0.1
2025-11-06 02:59:26.851762	postgres	127.0.0.1
2025-11-06 03:00:46.650802	postgres	\N
2025-11-06 03:00:49.920964	postgres	127.0.0.1
2025-11-06 03:02:51.866784	postgres	127.0.0.1
2025-11-06 03:03:24.517671	postgres	\N
2025-11-06 03:03:30.115872	postgres	127.0.0.1
2025-11-06 03:04:13.292802	postgres	127.0.0.1
2025-11-06 03:04:15.444427	postgres	127.0.0.1
2025-11-06 03:04:31.960323	postgres	127.0.0.1
2025-11-06 03:04:31.960442	postgres	127.0.0.1
2025-11-06 03:05:18.83591	postgres	127.0.0.1
2025-11-06 03:05:32.172041	postgres	\N
2025-11-06 03:05:37.921574	postgres	127.0.0.1
2025-11-06 03:09:41.80531	postgres	\N
2025-11-06 03:09:57.743356	postgres	\N
2025-11-06 03:11:42.242139	postgres	127.0.0.1
2025-11-06 03:12:53.719651	postgres	\N
2025-11-06 03:13:26.348873	postgres	\N
2025-11-06 03:13:36.260688	postgres	127.0.0.1
2025-11-06 03:15:53.766576	postgres	\N
2025-11-06 03:16:08.50462	postgres	\N
2025-11-06 03:19:33.457859	postgres	\N
2025-11-06 03:20:27.091168	postgres	\N
2025-11-06 03:20:37.568656	postgres	127.0.0.1
2025-11-06 03:20:42.702838	postgres	127.0.0.1
2025-11-06 03:20:44.019539	postgres	127.0.0.1
2025-11-06 03:20:44.582027	postgres	127.0.0.1
2025-11-06 03:20:44.964088	postgres	127.0.0.1
2025-11-06 03:20:45.659289	postgres	127.0.0.1
2025-11-06 03:20:46.486586	postgres	127.0.0.1
2025-11-06 03:21:06.040981	postgres	127.0.0.1
2025-11-06 03:21:38.396201	postgres	127.0.0.1
2025-11-06 03:21:44.60003	postgres	\N
2025-11-06 03:21:48.30934	postgres	127.0.0.1
2025-11-06 03:22:35.350061	postgres	127.0.0.1
2025-11-06 03:22:35.350106	postgres	127.0.0.1
2025-11-06 03:23:57.790688	postgres	127.0.0.1
2025-11-06 03:23:58.710654	postgres	127.0.0.1
2025-11-06 03:24:22.034838	postgres	127.0.0.1
2025-11-06 03:24:57.560706	postgres	127.0.0.1
2025-11-06 03:26:07.627037	postgres	127.0.0.1
2025-11-06 03:30:32.86853	postgres	127.0.0.1
2025-11-06 03:30:34.243627	postgres	127.0.0.1
2025-11-06 03:33:08.930684	postgres	127.0.0.1
2025-11-06 03:33:25.268507	postgres	127.0.0.1
2025-11-06 03:33:26.743073	postgres	127.0.0.1
2025-11-06 03:34:45.985632	postgres	127.0.0.1
2025-11-06 03:34:48.144798	postgres	127.0.0.1
2025-11-06 03:34:49.607471	postgres	127.0.0.1
2025-11-06 03:34:50.54069	postgres	127.0.0.1
2025-11-06 03:34:51.130625	postgres	127.0.0.1
2025-11-06 03:36:22.790248	postgres	127.0.0.1
2025-11-06 03:40:24.901658	postgres	127.0.0.1
2025-11-06 03:40:28.465082	postgres	127.0.0.1
2025-11-06 03:40:34.465007	postgres	127.0.0.1
2025-11-06 03:40:49.457695	postgres	127.0.0.1
2025-11-06 03:43:28.509245	postgres	127.0.0.1
2025-11-06 03:43:30.560188	postgres	127.0.0.1
2025-11-06 03:43:31.50613	postgres	127.0.0.1
2025-11-06 03:44:50.678405	postgres	127.0.0.1
2025-11-06 03:52:55.012829	postgres	127.0.0.1
2025-11-06 03:55:09.072261	postgres	127.0.0.1
2025-11-06 03:58:35.783948	postgres	\N
2025-11-06 04:01:51.126916	postgres	127.0.0.1
2025-11-06 04:02:04.555279	postgres	127.0.0.1
2025-11-06 04:04:05.286005	postgres	\N
2025-11-06 04:04:25.642937	postgres	127.0.0.1
2025-11-06 04:04:59.547322	postgres	127.0.0.1
2025-11-06 04:05:07.641436	postgres	\N
2025-11-06 04:05:46.264277	postgres	127.0.0.1
2025-11-06 04:09:21.517484	postgres	127.0.0.1
2025-11-06 04:09:29.554973	postgres	\N
2025-11-06 04:10:48.881442	postgres	\N
2025-11-06 04:11:15.103732	postgres	\N
2025-11-06 04:12:18.011218	postgres	127.0.0.1
2025-11-06 04:12:21.679603	postgres	127.0.0.1
2025-11-06 04:15:21.659471	postgres	\N
2025-11-06 04:16:15.079312	postgres	127.0.0.1
2025-11-06 04:19:04.995953	postgres	127.0.0.1
2025-11-06 04:19:05.912236	postgres	127.0.0.1
2025-11-06 04:19:06.821128	postgres	127.0.0.1
2025-11-06 04:19:07.699535	postgres	127.0.0.1
2025-11-06 04:19:08.48528	postgres	127.0.0.1
2025-11-06 04:19:10.240048	postgres	127.0.0.1
2025-11-06 04:19:11.089584	postgres	127.0.0.1
2025-11-06 04:19:11.834938	postgres	127.0.0.1
2025-11-06 04:19:13.681029	postgres	127.0.0.1
2025-11-06 04:19:14.192376	postgres	127.0.0.1
2025-11-06 04:19:40.1346	postgres	\N
2025-11-06 04:19:48.452592	postgres	\N
2025-11-06 04:20:48.930239	postgres	\N
2025-11-06 04:20:58.914399	postgres	127.0.0.1
2025-11-06 04:23:35.222033	postgres	\N
2025-11-06 04:23:40.972592	postgres	127.0.0.1
2025-11-06 04:24:12.728638	postgres	127.0.0.1
2025-11-06 04:25:08.880298	postgres	127.0.0.1
2025-11-06 04:25:21.548692	postgres	\N
2025-11-06 04:25:31.499905	postgres	\N
2025-11-06 04:25:38.901401	postgres	127.0.0.1
2025-11-06 04:40:56.087725	postgres	127.0.0.1
2025-11-06 04:41:45.132938	postgres	127.0.0.1
2025-11-06 04:42:09.375233	postgres	127.0.0.1
2025-11-19 21:44:28.489412	postgres	127.0.0.1
2025-11-19 21:44:28.489468	postgres	127.0.0.1
2025-11-19 21:44:40.882451	postgres	127.0.0.1
2025-11-19 21:59:46.079968	postgres	127.0.0.1
2025-11-19 21:59:50.284245	postgres	127.0.0.1
2025-11-19 22:02:36.723219	postgres	127.0.0.1
2025-11-19 22:02:39.424683	postgres	127.0.0.1
2025-11-19 22:02:45.154367	postgres	127.0.0.1
2025-11-19 22:03:22.541405	postgres	127.0.0.1
2025-11-19 22:05:37.546562	postgres	127.0.0.1
2025-11-19 22:05:39.534033	postgres	127.0.0.1
2025-11-21 21:04:03.494596	postgres	127.0.0.1
2025-11-21 22:32:29.48862	postgres	127.0.0.1
2025-11-21 22:32:29.488805	postgres	127.0.0.1
2025-11-21 22:32:40.67675	postgres	127.0.0.1
2025-11-21 22:32:42.494617	postgres	127.0.0.1
2025-11-21 22:35:28.541588	postgres	127.0.0.1
2025-11-21 22:35:35.417332	postgres	127.0.0.1
2025-11-21 22:37:52.06282	postgres	127.0.0.1
2025-11-21 22:37:54.623488	postgres	127.0.0.1
2025-11-21 22:38:53.882651	postgres	127.0.0.1
2025-11-21 22:39:10.687912	postgres	127.0.0.1
2025-11-21 22:40:06.166144	postgres	127.0.0.1
2025-11-21 22:40:06.165974	postgres	127.0.0.1
2025-11-21 22:40:15.309297	postgres	127.0.0.1
2025-11-21 22:41:01.719892	postgres	127.0.0.1
2025-11-21 22:41:02.49764	postgres	127.0.0.1
2025-11-21 22:41:22.2526	postgres	127.0.0.1
2025-11-21 22:44:07.231769	postgres	127.0.0.1
2025-11-21 22:44:16.225709	postgres	127.0.0.1
2025-11-21 22:44:17.863836	postgres	127.0.0.1
2025-11-21 22:44:58.229388	postgres	127.0.0.1
2025-11-21 22:45:47.799054	postgres	127.0.0.1
2025-11-21 22:45:55.082865	postgres	127.0.0.1
2025-11-21 22:45:58.246833	postgres	127.0.0.1
2025-11-21 22:46:00.491771	postgres	127.0.0.1
2025-11-21 22:47:10.280327	postgres	127.0.0.1
2025-11-21 22:47:13.163495	postgres	127.0.0.1
2025-11-21 22:47:14.519194	postgres	127.0.0.1
2025-11-21 22:47:19.794625	postgres	127.0.0.1
2025-11-21 22:47:21.411855	postgres	127.0.0.1
2025-11-21 22:47:23.222092	postgres	127.0.0.1
2025-11-21 22:47:23.739248	postgres	127.0.0.1
2025-11-21 22:47:25.459867	postgres	127.0.0.1
2025-11-21 22:47:27.064198	postgres	127.0.0.1
2025-11-21 22:47:27.938744	postgres	127.0.0.1
2025-11-21 22:47:28.567356	postgres	127.0.0.1
2025-11-21 22:47:29.911626	postgres	127.0.0.1
2025-11-21 22:52:47.447904	postgres	127.0.0.1
2025-11-21 22:52:48.304161	postgres	127.0.0.1
2025-11-21 22:54:02.583537	postgres	127.0.0.1
2025-11-21 22:54:05.761789	postgres	127.0.0.1
2025-11-21 23:02:50.026984	postgres	127.0.0.1
2025-11-21 23:02:52.283976	postgres	127.0.0.1
2025-11-21 23:03:33.849556	postgres	127.0.0.1
2025-11-21 23:03:38.378414	postgres	127.0.0.1
2025-11-21 23:04:19.32558	postgres	127.0.0.1
2025-11-21 23:04:24.779074	postgres	127.0.0.1
2025-11-21 23:04:27.294502	postgres	127.0.0.1
2025-11-21 23:06:28.506991	postgres	127.0.0.1
2025-11-21 23:07:35.6117	postgres	127.0.0.1
2025-11-21 23:07:38.891384	postgres	127.0.0.1
2025-11-21 23:11:12.321103	postgres	127.0.0.1
2025-11-21 23:11:15.905515	postgres	127.0.0.1
2025-11-21 23:11:20.088755	postgres	127.0.0.1
2025-11-21 23:11:22.845622	postgres	127.0.0.1
2025-11-21 23:11:25.784343	postgres	127.0.0.1
2025-11-21 23:11:26.959456	postgres	127.0.0.1
2025-11-21 23:11:27.917465	postgres	127.0.0.1
2025-11-21 23:11:28.621252	postgres	127.0.0.1
2025-11-21 23:11:29.557642	postgres	127.0.0.1
2025-11-21 23:11:34.61183	postgres	127.0.0.1
2025-11-21 23:16:21.334117	user1	127.0.0.1
2025-11-21 23:18:26.616567	user1	127.0.0.1
2025-11-21 23:20:18.8082	user1	127.0.0.1
2025-11-21 23:22:30.996877	user1	127.0.0.1
2025-11-21 23:23:10.907626	postgres	127.0.0.1
2025-11-21 23:23:13.397311	postgres	127.0.0.1
2025-11-21 23:27:00.491766	user1	127.0.0.1
2025-11-21 23:28:12.956767	user1	127.0.0.1
2025-11-21 23:30:40.348271	user1	\N
2025-11-21 23:33:44.699446	user1	\N
2025-11-21 23:34:19.359774	user2	\N
2025-11-21 23:38:07.138759	user1	\N
2025-11-21 23:39:25.541128	user1	\N
2025-11-21 23:39:51.682513	user2	\N
2025-11-21 23:40:51.718527	user1	\N
2025-11-21 23:43:04.098739	user1	\N
2025-11-21 23:51:17.486067	postgres	127.0.0.1
2025-11-21 23:56:56.17708	auditor_user	\N
2025-11-21 23:59:33.009694	auditor_user	\N
2025-11-22 00:01:36.514227	auditor_user	\N
2025-11-22 00:03:19.533657	postgres	127.0.0.1
2025-11-22 00:03:19.533496	postgres	127.0.0.1
2025-11-22 00:03:53.022639	postgres	127.0.0.1
2025-11-22 01:01:04.021183	postgres	127.0.0.1
2025-11-22 01:01:04.020966	postgres	127.0.0.1
2025-11-22 01:01:18.554417	postgres	127.0.0.1
2025-11-22 01:08:01.13787	user1	\N
2025-11-22 01:15:56.759458	user1	\N
2025-11-22 01:16:55.484372	user2	\N
2025-11-22 01:19:29.455265	auditor_user	\N
2025-11-22 01:24:15.92925	postgres	127.0.0.1
\.


--
-- Data for Name: incidenttype; Type: TABLE DATA; Schema: ref; Owner: postgres
--

COPY ref.incidenttype (id, name, description) FROM stdin;
2	Загазованность	Присутствие токсичных газов
3	Наводнение	Затопление территории
4	ДТП	Дорожно-транспортное происшествие
5	Обрушение	Обрушение здания или конструкции
6	Взрыв	Взрывные происшествия
7	Химическая авария	Разлив химических веществ
8	Электропроблемы	Пожары и аварии с электросетями
9	Медицинская помощь	Неотложная медицинская помощь
10	Прочее	Другие виды инцидентов
1	Пожар	UpdatedOwner
\.


--
-- Data for Name: responseplan; Type: TABLE DATA; Schema: ref; Owner: postgres
--

COPY ref.responseplan (id, plan_name, incident_type_id, description, last_updated) FROM stdin;
1	План пожар	1	План действий при пожаре	2025-10-22 21:38:24.520948
2	План газа	2	План действий при загазованности	2025-10-22 21:38:24.520948
3	План наводнения	3	План действий при наводнении	2025-10-22 21:38:24.520948
4	План ДТП	4	План действий при ДТП	2025-10-22 21:38:24.520948
5	План обрушения	5	План действий при обрушении	2025-10-22 21:38:24.520948
6	План взрыва	6	План действий при взрыве	2025-10-22 21:38:24.520948
7	План хим. аварии	7	План действий при химической аварии	2025-10-22 21:38:24.520948
8	План эл. аварии	8	План действий при авариях с электричеством	2025-10-22 21:38:24.520948
9	План мед. помощи	9	План действий при оказании медпомощи	2025-10-22 21:38:24.520948
10	План прочее	10	План действий при прочих инцидентах	2025-10-22 21:38:24.520948
\.


--
-- Data for Name: rolesegment; Type: TABLE DATA; Schema: ref; Owner: postgres
--

COPY ref.rolesegment (role_name, segment_id) FROM stdin;
role1	1
role2	2
auditor	0
\.


--
-- Data for Name: segment; Type: TABLE DATA; Schema: ref; Owner: postgres
--

COPY ref.segment (id, emergency_call_id, description) FROM stdin;
1	1	Сегмент 1
2	2	Сегмент 2
3	3	Сегмент 3
4	4	Сегмент 4
5	5	Сегмент 5
0	\N	Сегмент для аудитора
\.


--
-- Data for Name: usersegment; Type: TABLE DATA; Schema: ref; Owner: postgres
--

COPY ref.usersegment (username, segment_id) FROM stdin;
user1	1
user2	2
\.


--
-- Name: emergencycall_id_seq; Type: SEQUENCE SET; Schema: app; Owner: postgres
--

SELECT pg_catalog.setval('app.emergencycall_id_seq', 41, true);


--
-- Name: employee_id_seq; Type: SEQUENCE SET; Schema: app; Owner: postgres
--

SELECT pg_catalog.setval('app.employee_id_seq', 160, true);


--
-- Name: equipment_id_seq; Type: SEQUENCE SET; Schema: app; Owner: postgres
--

SELECT pg_catalog.setval('app.equipment_id_seq', 60, true);


--
-- Name: firestation_id_seq; Type: SEQUENCE SET; Schema: app; Owner: postgres
--

SELECT pg_catalog.setval('app.firestation_id_seq', 30, true);


--
-- Name: eventlog_id_seq; Type: SEQUENCE SET; Schema: audit; Owner: postgres
--

SELECT pg_catalog.setval('audit.eventlog_id_seq', 10, true);


--
-- Name: function_calls_id_seq; Type: SEQUENCE SET; Schema: audit; Owner: postgres
--

SELECT pg_catalog.setval('audit.function_calls_id_seq', 10, true);


--
-- Name: incidenttype_id_seq; Type: SEQUENCE SET; Schema: ref; Owner: postgres
--

SELECT pg_catalog.setval('ref.incidenttype_id_seq', 33, true);


--
-- Name: responseplan_id_seq; Type: SEQUENCE SET; Schema: ref; Owner: postgres
--

SELECT pg_catalog.setval('ref.responseplan_id_seq', 10, true);


--
-- Name: segment_id_seq; Type: SEQUENCE SET; Schema: ref; Owner: postgres
--

SELECT pg_catalog.setval('ref.segment_id_seq', 5, true);


--
-- Name: callassignment callassignment_pkey; Type: CONSTRAINT; Schema: app; Owner: postgres
--

ALTER TABLE ONLY app.callassignment
    ADD CONSTRAINT callassignment_pkey PRIMARY KEY (call_id, employee_id);


--
-- Name: emergencycall emergencycall_pkey; Type: CONSTRAINT; Schema: app; Owner: postgres
--

ALTER TABLE ONLY app.emergencycall
    ADD CONSTRAINT emergencycall_pkey PRIMARY KEY (id);


--
-- Name: employee employee_pkey; Type: CONSTRAINT; Schema: app; Owner: postgres
--

ALTER TABLE ONLY app.employee
    ADD CONSTRAINT employee_pkey PRIMARY KEY (id);


--
-- Name: equipment equipment_pkey; Type: CONSTRAINT; Schema: app; Owner: postgres
--

ALTER TABLE ONLY app.equipment
    ADD CONSTRAINT equipment_pkey PRIMARY KEY (id);


--
-- Name: equipmentassignment equipmentassignment_pkey; Type: CONSTRAINT; Schema: app; Owner: postgres
--

ALTER TABLE ONLY app.equipmentassignment
    ADD CONSTRAINT equipmentassignment_pkey PRIMARY KEY (call_id, equipment_id);


--
-- Name: firestation firestation_code_key; Type: CONSTRAINT; Schema: app; Owner: postgres
--

ALTER TABLE ONLY app.firestation
    ADD CONSTRAINT firestation_code_key UNIQUE (code);


--
-- Name: firestation firestation_pkey; Type: CONSTRAINT; Schema: app; Owner: postgres
--

ALTER TABLE ONLY app.firestation
    ADD CONSTRAINT firestation_pkey PRIMARY KEY (id);


--
-- Name: eventlog eventlog_pkey; Type: CONSTRAINT; Schema: audit; Owner: postgres
--

ALTER TABLE ONLY audit.eventlog
    ADD CONSTRAINT eventlog_pkey PRIMARY KEY (id);


--
-- Name: function_calls function_calls_pkey; Type: CONSTRAINT; Schema: audit; Owner: postgres
--

ALTER TABLE ONLY audit.function_calls
    ADD CONSTRAINT function_calls_pkey PRIMARY KEY (id);


--
-- Name: incidenttype incidenttype_name_key; Type: CONSTRAINT; Schema: ref; Owner: postgres
--

ALTER TABLE ONLY ref.incidenttype
    ADD CONSTRAINT incidenttype_name_key UNIQUE (name);


--
-- Name: incidenttype incidenttype_pkey; Type: CONSTRAINT; Schema: ref; Owner: postgres
--

ALTER TABLE ONLY ref.incidenttype
    ADD CONSTRAINT incidenttype_pkey PRIMARY KEY (id);


--
-- Name: responseplan responseplan_pkey; Type: CONSTRAINT; Schema: ref; Owner: postgres
--

ALTER TABLE ONLY ref.responseplan
    ADD CONSTRAINT responseplan_pkey PRIMARY KEY (id);


--
-- Name: responseplan responseplan_plan_name_key; Type: CONSTRAINT; Schema: ref; Owner: postgres
--

ALTER TABLE ONLY ref.responseplan
    ADD CONSTRAINT responseplan_plan_name_key UNIQUE (plan_name);


--
-- Name: rolesegment rolesegment_pkey; Type: CONSTRAINT; Schema: ref; Owner: postgres
--

ALTER TABLE ONLY ref.rolesegment
    ADD CONSTRAINT rolesegment_pkey PRIMARY KEY (role_name);


--
-- Name: segment segment_pkey; Type: CONSTRAINT; Schema: ref; Owner: postgres
--

ALTER TABLE ONLY ref.segment
    ADD CONSTRAINT segment_pkey PRIMARY KEY (id);


--
-- Name: usersegment usersegment_pkey; Type: CONSTRAINT; Schema: ref; Owner: postgres
--

ALTER TABLE ONLY ref.usersegment
    ADD CONSTRAINT usersegment_pkey PRIMARY KEY (username);


--
-- Name: idx_callassignment_segment_callid; Type: INDEX; Schema: app; Owner: postgres
--

CREATE INDEX idx_callassignment_segment_callid ON app.callassignment USING btree (segment_id, call_id);


--
-- Name: idx_emergencycall_segment_calltime; Type: INDEX; Schema: app; Owner: postgres
--

CREATE INDEX idx_emergencycall_segment_calltime ON app.emergencycall USING btree (segment_id, call_time);


--
-- Name: idx_employee_segment_firestation; Type: INDEX; Schema: app; Owner: postgres
--

CREATE INDEX idx_employee_segment_firestation ON app.employee USING btree (segment_id, fire_station_id);


--
-- Name: idx_equipment_segment_firestation; Type: INDEX; Schema: app; Owner: postgres
--

CREATE INDEX idx_equipment_segment_firestation ON app.equipment USING btree (segment_id, fire_station_id);


--
-- Name: idx_equipmentassignment_segment_callid; Type: INDEX; Schema: app; Owner: postgres
--

CREATE INDEX idx_equipmentassignment_segment_callid ON app.equipmentassignment USING btree (segment_id, call_id);


--
-- Name: idx_firestation_segment_code; Type: INDEX; Schema: app; Owner: postgres
--

CREATE INDEX idx_firestation_segment_code ON app.firestation USING btree (segment_id, code);


--
-- Name: index_eventlog_actor; Type: INDEX; Schema: audit; Owner: postgres
--

CREATE INDEX index_eventlog_actor ON audit.eventlog USING btree (actor_id);


--
-- Name: index_responseplan_incident_type; Type: INDEX; Schema: ref; Owner: postgres
--

CREATE INDEX index_responseplan_incident_type ON ref.responseplan USING btree (incident_type_id);


--
-- Name: callassignment callassignment_call_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: postgres
--

ALTER TABLE ONLY app.callassignment
    ADD CONSTRAINT callassignment_call_id_fkey FOREIGN KEY (call_id) REFERENCES app.emergencycall(id);


--
-- Name: callassignment callassignment_employee_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: postgres
--

ALTER TABLE ONLY app.callassignment
    ADD CONSTRAINT callassignment_employee_id_fkey FOREIGN KEY (employee_id) REFERENCES app.employee(id);


--
-- Name: callassignment callassignment_segment_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: postgres
--

ALTER TABLE ONLY app.callassignment
    ADD CONSTRAINT callassignment_segment_id_fkey FOREIGN KEY (segment_id) REFERENCES ref.segment(id);


--
-- Name: emergencycall emergencycall_segment_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: postgres
--

ALTER TABLE ONLY app.emergencycall
    ADD CONSTRAINT emergencycall_segment_id_fkey FOREIGN KEY (segment_id) REFERENCES ref.segment(id);


--
-- Name: emergencycall emergencycall_type_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: postgres
--

ALTER TABLE ONLY app.emergencycall
    ADD CONSTRAINT emergencycall_type_id_fkey FOREIGN KEY (type_id) REFERENCES ref.incidenttype(id);


--
-- Name: employee employee_fire_station_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: postgres
--

ALTER TABLE ONLY app.employee
    ADD CONSTRAINT employee_fire_station_id_fkey FOREIGN KEY (fire_station_id) REFERENCES app.firestation(id);


--
-- Name: employee employee_segment_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: postgres
--

ALTER TABLE ONLY app.employee
    ADD CONSTRAINT employee_segment_id_fkey FOREIGN KEY (segment_id) REFERENCES ref.segment(id);


--
-- Name: equipment equipment_fire_station_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: postgres
--

ALTER TABLE ONLY app.equipment
    ADD CONSTRAINT equipment_fire_station_id_fkey FOREIGN KEY (fire_station_id) REFERENCES app.firestation(id);


--
-- Name: equipment equipment_segment_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: postgres
--

ALTER TABLE ONLY app.equipment
    ADD CONSTRAINT equipment_segment_id_fkey FOREIGN KEY (segment_id) REFERENCES ref.segment(id);


--
-- Name: equipmentassignment equipmentassignment_call_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: postgres
--

ALTER TABLE ONLY app.equipmentassignment
    ADD CONSTRAINT equipmentassignment_call_id_fkey FOREIGN KEY (call_id) REFERENCES app.emergencycall(id);


--
-- Name: equipmentassignment equipmentassignment_equipment_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: postgres
--

ALTER TABLE ONLY app.equipmentassignment
    ADD CONSTRAINT equipmentassignment_equipment_id_fkey FOREIGN KEY (equipment_id) REFERENCES app.equipment(id);


--
-- Name: equipmentassignment equipmentassignment_segment_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: postgres
--

ALTER TABLE ONLY app.equipmentassignment
    ADD CONSTRAINT equipmentassignment_segment_id_fkey FOREIGN KEY (segment_id) REFERENCES ref.segment(id);


--
-- Name: firestation firestation_segment_id_fkey; Type: FK CONSTRAINT; Schema: app; Owner: postgres
--

ALTER TABLE ONLY app.firestation
    ADD CONSTRAINT firestation_segment_id_fkey FOREIGN KEY (segment_id) REFERENCES ref.segment(id);


--
-- Name: eventlog eventlog_actor_id_fkey; Type: FK CONSTRAINT; Schema: audit; Owner: postgres
--

ALTER TABLE ONLY audit.eventlog
    ADD CONSTRAINT eventlog_actor_id_fkey FOREIGN KEY (actor_id) REFERENCES app.employee(id);


--
-- Name: responseplan responseplan_incident_type_id_fkey; Type: FK CONSTRAINT; Schema: ref; Owner: postgres
--

ALTER TABLE ONLY ref.responseplan
    ADD CONSTRAINT responseplan_incident_type_id_fkey FOREIGN KEY (incident_type_id) REFERENCES ref.incidenttype(id);


--
-- Name: rolesegment rolesegment_segment_id_fkey; Type: FK CONSTRAINT; Schema: ref; Owner: postgres
--

ALTER TABLE ONLY ref.rolesegment
    ADD CONSTRAINT rolesegment_segment_id_fkey FOREIGN KEY (segment_id) REFERENCES ref.segment(id);


--
-- Name: segment segment_emergency_call_id_fkey; Type: FK CONSTRAINT; Schema: ref; Owner: postgres
--

ALTER TABLE ONLY ref.segment
    ADD CONSTRAINT segment_emergency_call_id_fkey FOREIGN KEY (emergency_call_id) REFERENCES app.emergencycall(id);


--
-- Name: usersegment usersegment_segment_id_fkey; Type: FK CONSTRAINT; Schema: ref; Owner: postgres
--

ALTER TABLE ONLY ref.usersegment
    ADD CONSTRAINT usersegment_segment_id_fkey FOREIGN KEY (segment_id) REFERENCES ref.segment(id);


--
-- Name: callassignment; Type: ROW SECURITY; Schema: app; Owner: postgres
--

ALTER TABLE app.callassignment ENABLE ROW LEVEL SECURITY;

--
-- Name: callassignment callassignment_delete; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY callassignment_delete ON app.callassignment FOR DELETE USING ((segment_id = public.get_user_segment((CURRENT_USER)::text)));


--
-- Name: callassignment callassignment_insert; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY callassignment_insert ON app.callassignment FOR INSERT WITH CHECK ((segment_id = public.get_user_segment((CURRENT_USER)::text)));


--
-- Name: callassignment callassignment_select; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY callassignment_select ON app.callassignment FOR SELECT USING ((segment_id = public.get_user_segment((CURRENT_USER)::text)));


--
-- Name: callassignment callassignment_select_auditor; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY callassignment_select_auditor ON app.callassignment FOR SELECT TO auditor USING (true);


--
-- Name: callassignment callassignment_update; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY callassignment_update ON app.callassignment FOR UPDATE USING ((segment_id = public.get_user_segment((CURRENT_USER)::text))) WITH CHECK ((segment_id = public.get_user_segment((CURRENT_USER)::text)));


--
-- Name: emergencycall; Type: ROW SECURITY; Schema: app; Owner: postgres
--

ALTER TABLE app.emergencycall ENABLE ROW LEVEL SECURITY;

--
-- Name: emergencycall emergencycall_delete; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY emergencycall_delete ON app.emergencycall FOR DELETE USING ((segment_id = public.get_user_segment((CURRENT_USER)::text)));


--
-- Name: emergencycall emergencycall_insert; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY emergencycall_insert ON app.emergencycall FOR INSERT WITH CHECK ((segment_id = public.get_user_segment((CURRENT_USER)::text)));


--
-- Name: emergencycall emergencycall_select; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY emergencycall_select ON app.emergencycall FOR SELECT USING ((segment_id = public.get_user_segment((CURRENT_USER)::text)));


--
-- Name: emergencycall emergencycall_select_auditor; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY emergencycall_select_auditor ON app.emergencycall FOR SELECT TO auditor USING (true);


--
-- Name: emergencycall emergencycall_update; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY emergencycall_update ON app.emergencycall FOR UPDATE USING ((segment_id = public.get_user_segment((CURRENT_USER)::text))) WITH CHECK ((segment_id = public.get_user_segment((CURRENT_USER)::text)));


--
-- Name: employee; Type: ROW SECURITY; Schema: app; Owner: postgres
--

ALTER TABLE app.employee ENABLE ROW LEVEL SECURITY;

--
-- Name: employee employee_delete; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY employee_delete ON app.employee FOR DELETE USING ((segment_id = public.get_user_segment((CURRENT_USER)::text)));


--
-- Name: employee employee_insert; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY employee_insert ON app.employee FOR INSERT WITH CHECK ((segment_id = public.get_user_segment((CURRENT_USER)::text)));


--
-- Name: employee employee_select; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY employee_select ON app.employee FOR SELECT USING ((segment_id = public.get_user_segment((CURRENT_USER)::text)));


--
-- Name: employee employee_select_auditor; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY employee_select_auditor ON app.employee FOR SELECT TO auditor USING (true);


--
-- Name: employee employee_update; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY employee_update ON app.employee FOR UPDATE USING ((segment_id = public.get_user_segment((CURRENT_USER)::text))) WITH CHECK ((segment_id = public.get_user_segment((CURRENT_USER)::text)));


--
-- Name: equipment; Type: ROW SECURITY; Schema: app; Owner: postgres
--

ALTER TABLE app.equipment ENABLE ROW LEVEL SECURITY;

--
-- Name: equipment equipment_delete; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY equipment_delete ON app.equipment FOR DELETE USING ((segment_id = public.get_user_segment((CURRENT_USER)::text)));


--
-- Name: equipment equipment_insert; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY equipment_insert ON app.equipment FOR INSERT WITH CHECK ((segment_id = public.get_user_segment((CURRENT_USER)::text)));


--
-- Name: equipment equipment_select; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY equipment_select ON app.equipment FOR SELECT USING ((segment_id = public.get_user_segment((CURRENT_USER)::text)));


--
-- Name: equipment equipment_select_auditor; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY equipment_select_auditor ON app.equipment FOR SELECT TO auditor USING (true);


--
-- Name: equipment equipment_update; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY equipment_update ON app.equipment FOR UPDATE USING ((segment_id = public.get_user_segment((CURRENT_USER)::text))) WITH CHECK ((segment_id = public.get_user_segment((CURRENT_USER)::text)));


--
-- Name: equipmentassignment; Type: ROW SECURITY; Schema: app; Owner: postgres
--

ALTER TABLE app.equipmentassignment ENABLE ROW LEVEL SECURITY;

--
-- Name: equipmentassignment equipmentassignment_delete; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY equipmentassignment_delete ON app.equipmentassignment FOR DELETE USING ((segment_id = public.get_user_segment((CURRENT_USER)::text)));


--
-- Name: equipmentassignment equipmentassignment_insert; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY equipmentassignment_insert ON app.equipmentassignment FOR INSERT WITH CHECK ((segment_id = public.get_user_segment((CURRENT_USER)::text)));


--
-- Name: equipmentassignment equipmentassignment_select; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY equipmentassignment_select ON app.equipmentassignment FOR SELECT USING ((segment_id = public.get_user_segment((CURRENT_USER)::text)));


--
-- Name: equipmentassignment equipmentassignment_select_auditor; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY equipmentassignment_select_auditor ON app.equipmentassignment FOR SELECT TO auditor USING (true);


--
-- Name: equipmentassignment equipmentassignment_update; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY equipmentassignment_update ON app.equipmentassignment FOR UPDATE USING ((segment_id = public.get_user_segment((CURRENT_USER)::text))) WITH CHECK ((segment_id = public.get_user_segment((CURRENT_USER)::text)));


--
-- Name: firestation; Type: ROW SECURITY; Schema: app; Owner: postgres
--

ALTER TABLE app.firestation ENABLE ROW LEVEL SECURITY;

--
-- Name: firestation firestation_delete; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY firestation_delete ON app.firestation FOR DELETE USING ((segment_id = public.get_user_segment((CURRENT_USER)::text)));


--
-- Name: firestation firestation_insert; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY firestation_insert ON app.firestation FOR INSERT WITH CHECK ((segment_id = public.get_user_segment((CURRENT_USER)::text)));


--
-- Name: firestation firestation_select; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY firestation_select ON app.firestation FOR SELECT USING ((segment_id = public.get_user_segment((CURRENT_USER)::text)));


--
-- Name: firestation firestation_select_auditor; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY firestation_select_auditor ON app.firestation FOR SELECT TO auditor USING (true);


--
-- Name: firestation firestation_update; Type: POLICY; Schema: app; Owner: postgres
--

CREATE POLICY firestation_update ON app.firestation FOR UPDATE USING ((segment_id = public.get_user_segment((CURRENT_USER)::text))) WITH CHECK ((segment_id = public.get_user_segment((CURRENT_USER)::text)));


--
-- Name: SCHEMA app; Type: ACL; Schema: -; Owner: postgres
--

GRANT USAGE ON SCHEMA app TO app_reader;
GRANT USAGE ON SCHEMA app TO app_writer;
GRANT ALL ON SCHEMA app TO app_owner;
GRANT USAGE ON SCHEMA app TO dml_admin;
GRANT ALL ON SCHEMA app TO ddl_admin;
GRANT USAGE ON SCHEMA app TO PUBLIC;


--
-- Name: SCHEMA audit; Type: ACL; Schema: -; Owner: postgres
--

GRANT USAGE ON SCHEMA audit TO auditor;
GRANT USAGE ON SCHEMA audit TO dml_admin;
GRANT ALL ON SCHEMA audit TO ddl_admin;


--
-- Name: SCHEMA public; Type: ACL; Schema: -; Owner: pg_database_owner
--

GRANT ALL ON SCHEMA public TO ddl_admin;


--
-- Name: SCHEMA ref; Type: ACL; Schema: -; Owner: postgres
--

GRANT USAGE ON SCHEMA ref TO app_reader;
GRANT ALL ON SCHEMA ref TO app_owner;
GRANT USAGE ON SCHEMA ref TO dml_admin;
GRANT ALL ON SCHEMA ref TO ddl_admin;


--
-- Name: SCHEMA stg; Type: ACL; Schema: -; Owner: postgres
--

GRANT ALL ON SCHEMA stg TO ddl_admin;


--
-- Name: TABLE callassignment; Type: ACL; Schema: app; Owner: postgres
--

GRANT SELECT ON TABLE app.callassignment TO app_reader;
GRANT SELECT,INSERT,UPDATE ON TABLE app.callassignment TO app_writer;
GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,TRUNCATE,UPDATE ON TABLE app.callassignment TO app_owner;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE app.callassignment TO dml_admin;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE app.callassignment TO user1;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE app.callassignment TO user2;
GRANT SELECT ON TABLE app.callassignment TO auditor_user;


--
-- Name: TABLE emergencycall; Type: ACL; Schema: app; Owner: postgres
--

GRANT SELECT ON TABLE app.emergencycall TO app_reader;
GRANT SELECT,INSERT,UPDATE ON TABLE app.emergencycall TO app_writer;
GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,TRUNCATE,UPDATE ON TABLE app.emergencycall TO app_owner;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE app.emergencycall TO dml_admin;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE app.emergencycall TO user1;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE app.emergencycall TO user2;
GRANT SELECT ON TABLE app.emergencycall TO auditor_user;


--
-- Name: SEQUENCE emergencycall_id_seq; Type: ACL; Schema: app; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE app.emergencycall_id_seq TO app_reader;
GRANT ALL ON SEQUENCE app.emergencycall_id_seq TO app_writer;
GRANT ALL ON SEQUENCE app.emergencycall_id_seq TO app_owner;
GRANT ALL ON SEQUENCE app.emergencycall_id_seq TO dml_admin;
GRANT ALL ON SEQUENCE app.emergencycall_id_seq TO user1;
GRANT ALL ON SEQUENCE app.emergencycall_id_seq TO user2;


--
-- Name: TABLE employee; Type: ACL; Schema: app; Owner: postgres
--

GRANT SELECT ON TABLE app.employee TO app_reader;
GRANT SELECT,INSERT,UPDATE ON TABLE app.employee TO app_writer;
GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,TRUNCATE,UPDATE ON TABLE app.employee TO app_owner;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE app.employee TO dml_admin;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE app.employee TO user1;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE app.employee TO user2;
GRANT SELECT ON TABLE app.employee TO auditor_user;


--
-- Name: SEQUENCE employee_id_seq; Type: ACL; Schema: app; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE app.employee_id_seq TO app_reader;
GRANT ALL ON SEQUENCE app.employee_id_seq TO app_writer;
GRANT ALL ON SEQUENCE app.employee_id_seq TO app_owner;
GRANT ALL ON SEQUENCE app.employee_id_seq TO dml_admin;


--
-- Name: TABLE equipment; Type: ACL; Schema: app; Owner: postgres
--

GRANT SELECT ON TABLE app.equipment TO app_reader;
GRANT SELECT,INSERT,UPDATE ON TABLE app.equipment TO app_writer;
GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,TRUNCATE,UPDATE ON TABLE app.equipment TO app_owner;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE app.equipment TO dml_admin;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE app.equipment TO user1;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE app.equipment TO user2;
GRANT SELECT ON TABLE app.equipment TO auditor_user;


--
-- Name: SEQUENCE equipment_id_seq; Type: ACL; Schema: app; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE app.equipment_id_seq TO app_reader;
GRANT ALL ON SEQUENCE app.equipment_id_seq TO app_writer;
GRANT ALL ON SEQUENCE app.equipment_id_seq TO app_owner;
GRANT ALL ON SEQUENCE app.equipment_id_seq TO dml_admin;


--
-- Name: TABLE equipmentassignment; Type: ACL; Schema: app; Owner: postgres
--

GRANT SELECT ON TABLE app.equipmentassignment TO app_reader;
GRANT SELECT,INSERT,UPDATE ON TABLE app.equipmentassignment TO app_writer;
GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,TRUNCATE,UPDATE ON TABLE app.equipmentassignment TO app_owner;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE app.equipmentassignment TO dml_admin;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE app.equipmentassignment TO user1;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE app.equipmentassignment TO user2;
GRANT SELECT ON TABLE app.equipmentassignment TO auditor_user;


--
-- Name: TABLE firestation; Type: ACL; Schema: app; Owner: postgres
--

GRANT SELECT ON TABLE app.firestation TO app_reader;
GRANT SELECT,INSERT,UPDATE ON TABLE app.firestation TO app_writer;
GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,TRUNCATE,UPDATE ON TABLE app.firestation TO app_owner;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE app.firestation TO dml_admin;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE app.firestation TO user1;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE app.firestation TO user2;
GRANT SELECT ON TABLE app.firestation TO auditor_user;


--
-- Name: SEQUENCE firestation_id_seq; Type: ACL; Schema: app; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE app.firestation_id_seq TO app_reader;
GRANT ALL ON SEQUENCE app.firestation_id_seq TO app_writer;
GRANT ALL ON SEQUENCE app.firestation_id_seq TO app_owner;
GRANT ALL ON SEQUENCE app.firestation_id_seq TO dml_admin;


--
-- Name: TABLE eventlog; Type: ACL; Schema: audit; Owner: postgres
--

GRANT SELECT ON TABLE audit.eventlog TO auditor;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE audit.eventlog TO dml_admin;


--
-- Name: SEQUENCE eventlog_id_seq; Type: ACL; Schema: audit; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE audit.eventlog_id_seq TO auditor;
GRANT ALL ON SEQUENCE audit.eventlog_id_seq TO dml_admin;


--
-- Name: TABLE function_calls; Type: ACL; Schema: audit; Owner: postgres
--

GRANT SELECT ON TABLE audit.function_calls TO auditor;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE audit.function_calls TO dml_admin;


--
-- Name: SEQUENCE function_calls_id_seq; Type: ACL; Schema: audit; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE audit.function_calls_id_seq TO auditor;
GRANT ALL ON SEQUENCE audit.function_calls_id_seq TO dml_admin;


--
-- Name: TABLE login_log; Type: ACL; Schema: audit; Owner: postgres
--

GRANT SELECT ON TABLE audit.login_log TO auditor;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE audit.login_log TO dml_admin;


--
-- Name: TABLE incidenttype; Type: ACL; Schema: ref; Owner: postgres
--

GRANT SELECT ON TABLE ref.incidenttype TO app_reader;
GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,TRUNCATE,UPDATE ON TABLE ref.incidenttype TO app_owner;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE ref.incidenttype TO dml_admin;
GRANT SELECT ON TABLE ref.incidenttype TO user1;
GRANT SELECT ON TABLE ref.incidenttype TO user2;


--
-- Name: SEQUENCE incidenttype_id_seq; Type: ACL; Schema: ref; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE ref.incidenttype_id_seq TO app_reader;
GRANT ALL ON SEQUENCE ref.incidenttype_id_seq TO app_owner;
GRANT ALL ON SEQUENCE ref.incidenttype_id_seq TO dml_admin;


--
-- Name: TABLE responseplan; Type: ACL; Schema: ref; Owner: postgres
--

GRANT SELECT ON TABLE ref.responseplan TO app_reader;
GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,TRUNCATE,UPDATE ON TABLE ref.responseplan TO app_owner;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE ref.responseplan TO dml_admin;
GRANT SELECT ON TABLE ref.responseplan TO user1;
GRANT SELECT ON TABLE ref.responseplan TO user2;


--
-- Name: SEQUENCE responseplan_id_seq; Type: ACL; Schema: ref; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE ref.responseplan_id_seq TO app_reader;
GRANT ALL ON SEQUENCE ref.responseplan_id_seq TO app_owner;
GRANT ALL ON SEQUENCE ref.responseplan_id_seq TO dml_admin;


--
-- Name: TABLE rolesegment; Type: ACL; Schema: ref; Owner: postgres
--

GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,TRUNCATE,UPDATE ON TABLE ref.rolesegment TO app_owner;
GRANT SELECT ON TABLE ref.rolesegment TO app_reader;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE ref.rolesegment TO dml_admin;
GRANT SELECT ON TABLE ref.rolesegment TO user1;
GRANT SELECT ON TABLE ref.rolesegment TO user2;


--
-- Name: TABLE segment; Type: ACL; Schema: ref; Owner: postgres
--

GRANT ALL ON TABLE ref.segment TO app_owner;
GRANT SELECT ON TABLE ref.segment TO app_reader;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE ref.segment TO dml_admin;
GRANT ALL ON TABLE ref.segment TO ddl_admin;
GRANT SELECT ON TABLE ref.segment TO user1;
GRANT SELECT ON TABLE ref.segment TO user2;


--
-- Name: SEQUENCE segment_id_seq; Type: ACL; Schema: ref; Owner: postgres
--

GRANT ALL ON SEQUENCE ref.segment_id_seq TO app_owner;
GRANT SELECT,USAGE ON SEQUENCE ref.segment_id_seq TO app_reader;
GRANT ALL ON SEQUENCE ref.segment_id_seq TO dml_admin;


--
-- Name: TABLE usersegment; Type: ACL; Schema: ref; Owner: postgres
--

GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,TRUNCATE,UPDATE ON TABLE ref.usersegment TO app_owner;
GRANT SELECT ON TABLE ref.usersegment TO app_reader;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE ref.usersegment TO dml_admin;
GRANT SELECT ON TABLE ref.usersegment TO user1;
GRANT SELECT ON TABLE ref.usersegment TO user2;


--
-- Name: DEFAULT PRIVILEGES FOR SEQUENCES; Type: DEFAULT ACL; Schema: app; Owner: ddl_admin
--

ALTER DEFAULT PRIVILEGES FOR ROLE ddl_admin IN SCHEMA app GRANT USAGE ON SEQUENCES TO ddl_admin;


--
-- Name: DEFAULT PRIVILEGES FOR SEQUENCES; Type: DEFAULT ACL; Schema: app; Owner: postgres
--

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA app GRANT ALL ON SEQUENCES TO app_owner;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA app GRANT SELECT,USAGE ON SEQUENCES TO app_reader;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA app GRANT ALL ON SEQUENCES TO app_writer;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA app GRANT ALL ON SEQUENCES TO dml_admin;


--
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: app; Owner: ddl_admin
--

ALTER DEFAULT PRIVILEGES FOR ROLE ddl_admin IN SCHEMA app GRANT REFERENCES,TRIGGER ON TABLES TO ddl_admin;


--
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: app; Owner: postgres
--

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA app GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,TRUNCATE,UPDATE ON TABLES TO app_owner;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA app GRANT SELECT ON TABLES TO app_reader;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA app GRANT SELECT,INSERT,UPDATE ON TABLES TO app_writer;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA app GRANT SELECT,INSERT,DELETE,UPDATE ON TABLES TO dml_admin;


--
-- Name: DEFAULT PRIVILEGES FOR SEQUENCES; Type: DEFAULT ACL; Schema: audit; Owner: ddl_admin
--

ALTER DEFAULT PRIVILEGES FOR ROLE ddl_admin IN SCHEMA audit GRANT USAGE ON SEQUENCES TO ddl_admin;


--
-- Name: DEFAULT PRIVILEGES FOR SEQUENCES; Type: DEFAULT ACL; Schema: audit; Owner: postgres
--

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA audit GRANT SELECT,USAGE ON SEQUENCES TO auditor;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA audit GRANT ALL ON SEQUENCES TO dml_admin;


--
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: audit; Owner: ddl_admin
--

ALTER DEFAULT PRIVILEGES FOR ROLE ddl_admin IN SCHEMA audit GRANT REFERENCES,TRIGGER ON TABLES TO ddl_admin;


--
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: audit; Owner: postgres
--

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA audit GRANT SELECT ON TABLES TO auditor;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA audit GRANT SELECT,INSERT,DELETE,UPDATE ON TABLES TO dml_admin;


--
-- Name: DEFAULT PRIVILEGES FOR SEQUENCES; Type: DEFAULT ACL; Schema: public; Owner: ddl_admin
--

ALTER DEFAULT PRIVILEGES FOR ROLE ddl_admin IN SCHEMA public GRANT USAGE ON SEQUENCES TO ddl_admin;


--
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: public; Owner: ddl_admin
--

ALTER DEFAULT PRIVILEGES FOR ROLE ddl_admin IN SCHEMA public GRANT REFERENCES,TRIGGER ON TABLES TO ddl_admin;


--
-- Name: DEFAULT PRIVILEGES FOR SEQUENCES; Type: DEFAULT ACL; Schema: ref; Owner: ddl_admin
--

ALTER DEFAULT PRIVILEGES FOR ROLE ddl_admin IN SCHEMA ref GRANT USAGE ON SEQUENCES TO ddl_admin;


--
-- Name: DEFAULT PRIVILEGES FOR SEQUENCES; Type: DEFAULT ACL; Schema: ref; Owner: postgres
--

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA ref GRANT ALL ON SEQUENCES TO app_owner;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA ref GRANT SELECT,USAGE ON SEQUENCES TO app_reader;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA ref GRANT ALL ON SEQUENCES TO dml_admin;


--
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: ref; Owner: ddl_admin
--

ALTER DEFAULT PRIVILEGES FOR ROLE ddl_admin IN SCHEMA ref GRANT REFERENCES,TRIGGER ON TABLES TO ddl_admin;


--
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: ref; Owner: postgres
--

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA ref GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,TRUNCATE,UPDATE ON TABLES TO app_owner;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA ref GRANT SELECT ON TABLES TO app_reader;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA ref GRANT SELECT,INSERT,DELETE,UPDATE ON TABLES TO dml_admin;


--
-- Name: DEFAULT PRIVILEGES FOR SEQUENCES; Type: DEFAULT ACL; Schema: stg; Owner: ddl_admin
--

ALTER DEFAULT PRIVILEGES FOR ROLE ddl_admin IN SCHEMA stg GRANT USAGE ON SEQUENCES TO ddl_admin;


--
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: stg; Owner: ddl_admin
--

ALTER DEFAULT PRIVILEGES FOR ROLE ddl_admin IN SCHEMA stg GRANT REFERENCES,TRIGGER ON TABLES TO ddl_admin;


--
-- Name: login_audit_tg; Type: EVENT TRIGGER; Schema: -; Owner: postgres
--

CREATE EVENT TRIGGER login_audit_tg ON login
   EXECUTE FUNCTION audit.login_audit();


ALTER EVENT TRIGGER login_audit_tg OWNER TO postgres;

--
-- PostgreSQL database dump complete
--

\unrestrict keU2BNTkDfHiI4SwW2clwnncK2LdHDWwWthCCXLJebl5k3dnMek9uZxM8Hchf5X

