\set ON_ERROR_STOP on

CREATE OR REPLACE FUNCTION postgisftw.taihu_nearby_total_phosphorus(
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
    total_phosphorus_raw text,
    delta_mg_l numeric,
    unit text,
    quality_flag text,
    source_workbook text,
    source_cell text,
    geom geometry
)
LANGUAGE sql STABLE AS $$
    WITH center_reading AS (
        SELECT tp.total_phosphorus_mg_l
        FROM public.taihu_total_phosphorus AS tp
        WHERE tp.station_code = center_code
          AND tp.sample_year = query_year
          AND tp.sample_month = query_month
    )
    SELECT
        nearby.station_code,
        nearby.station_name,
        nearby.distance_m,
        tp.sample_year,
        tp.sample_month,
        tp.total_phosphorus_raw,
        ROUND(tp.total_phosphorus_mg_l - c.total_phosphorus_mg_l, 4),
        tp.unit,
        tp.quality_flag,
        tp.source_workbook,
        tp.source_cell,
        nearby.geom
    FROM postgisftw.taihu_nearby_stations(center_code, radius_m) AS nearby
    JOIN public.taihu_total_phosphorus AS tp
      ON tp.station_code = nearby.station_code
     AND tp.sample_year = query_year
     AND tp.sample_month = query_month
    CROSS JOIN center_reading AS c;
$$;