-- 依赖 02_taihu_setup.sql 和 03_taihu_water_quality.sql。
-- 按中心站、半径（米）、年份和月份查询太湖历史水质。
\set ON_ERROR_STOP on

CREATE OR REPLACE FUNCTION postgisftw.taihu_nearby_water_quality(
    center_code text,
    radius_m double precision,
    query_year integer,
    query_month integer
)
RETURNS TABLE (
    station_code text,
    station_name text,
    distance_m integer,
    sample_year smallint,
    sample_month smallint,
    water_temperature_c numeric,
    dissolved_oxygen_mg_l numeric,
    total_phosphorus_mg_l numeric,
    total_nitrogen_mg_l numeric,
    geom geometry
)
LANGUAGE sql STABLE AS $$
    SELECT
        nearby.station_code,
        nearby.station_name,
        nearby.distance_m,
        quality.sample_year,
        quality.sample_month,
        quality.water_temperature_c,
        quality.dissolved_oxygen_mg_l,
        quality.total_phosphorus_mg_l,
        quality.total_nitrogen_mg_l,
        nearby.geom
    FROM postgisftw.taihu_nearby_stations(center_code, radius_m) AS nearby
    JOIN public.taihu_water_quality AS quality
        ON quality.station_code = nearby.station_code
    WHERE quality.sample_year = query_year
      AND quality.sample_month = query_month;
$$;

-- 手动验收。预期 THL00 距离 0 米、溶解氧 9.97 mg/L，
-- THL01 距离 4206 米、溶解氧 10.60 mg/L。
-- SELECT station_code, distance_m, dissolved_oxygen_mg_l
-- FROM postgisftw.taihu_nearby_water_quality('THL00', 5000, 2007, 1)
-- ORDER BY distance_m, station_code;