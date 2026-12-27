-- 在已连接的新建空数据库中执行本文件。
BEGIN;

CREATE EXTENSION IF NOT EXISTS postgis;
CREATE SCHEMA IF NOT EXISTS postgisftw;

CREATE TABLE public.stations (
    station_id integer PRIMARY KEY,
    site_type text NOT NULL,
    geom geometry(Point, 4326) NOT NULL
);

INSERT INTO public.stations (station_id, site_type, geom) VALUES
    (1, 'stream', ST_SetSRID(ST_MakePoint(-77.00, 38.90), 4326)),
    (2, 'lake',   ST_SetSRID(ST_MakePoint(-77.01, 38.90), 4326)),
    (3, 'stream', ST_SetSRID(ST_MakePoint(-77.10, 38.90), 4326));

CREATE FUNCTION postgisftw.nearby_stations(
    lon double precision,
    lat double precision,
    radius_m double precision,
    station_type text
)
RETURNS TABLE (station_id integer, site_type text, geom geometry)
LANGUAGE sql STABLE AS $$
    SELECT s.station_id, s.site_type, s.geom
    FROM public.stations AS s
    WHERE s.site_type = station_type
      AND ST_DWithin(
          s.geom::geography,
          ST_SetSRID(ST_MakePoint(lon, lat), 4326)::geography,
          radius_m
      );
$$;

COMMIT;

-- 验收用例，中心坐标均为 (-77, 38.90)：
-- 1500 米内的 stream → 站点 1
-- 1500 米内的 lake   → 站点 2
--  500 米内的 lake   → 0 条