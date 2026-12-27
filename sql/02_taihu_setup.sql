-- 从项目根目录用 psql 在新建的空数据库中运行本脚本。
\set ON_ERROR_STOP on

BEGIN;

CREATE EXTENSION IF NOT EXISTS postgis;
CREATE SCHEMA IF NOT EXISTS postgisftw;

-- 建表，经纬度自动生成空间点。
CREATE TABLE public.taihu_stations (
    station_code text PRIMARY KEY,
    station_name text NOT NULL,
    longitude double precision NOT NULL,
    latitude double precision NOT NULL,
    geom geometry(Point, 4326) GENERATED ALWAYS AS (
        ST_SetSRID(ST_MakePoint(longitude, latitude), 4326)
    ) STORED
);

-- 导入点位。psql 的 \copy 命令写在同一行。
\copy public.taihu_stations (station_code, station_name, longitude, latitude) FROM 'data/taihu_stations.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')

-- 按中心站点编号和半径查询，半径单位为米，结果包含中心站。
CREATE FUNCTION postgisftw.taihu_nearby_stations(
    center_code text,
    radius_m double precision
)
RETURNS TABLE (
    station_code text,
    station_name text,
    distance_m integer,
    geom geometry
)
LANGUAGE sql STABLE AS $$
    WITH center AS (
        SELECT t.geom::geography AS location
        FROM public.taihu_stations AS t
        WHERE t.station_code = center_code
    )
    SELECT s.station_code,
           s.station_name,
           ROUND(ST_Distance(s.geom::geography, c.location)::numeric)::integer,
           s.geom
    FROM public.taihu_stations AS s
    CROSS JOIN center AS c
    WHERE ST_DWithin(s.geom::geography, c.location, radius_m);
$$;

COMMIT;

-- 手动验收。预期返回 THL00（0 米）和 THL01（4206 米）。
-- SELECT station_code, station_name, distance_m
-- FROM postgisftw.taihu_nearby_stations('THL00', 5000)
-- ORDER BY distance_m;