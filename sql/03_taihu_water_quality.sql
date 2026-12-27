\set ON_ERROR_STOP on

BEGIN;

CREATE TABLE public.taihu_water_quality (
    network_station_code text NOT NULL,
    sample_year smallint NOT NULL,
    sample_month smallint NOT NULL CHECK (sample_month BETWEEN 1 AND 12),
    station_code text NOT NULL REFERENCES public.taihu_stations (station_code),
    transparency_m numeric,
    water_depth_m numeric,
    water_temperature_c numeric,
    conductivity_us_cm numeric,
    suspended_solids_mg_l numeric,
    dissolved_oxygen_mg_l numeric,
    ph numeric,
    silicate_mg_l numeric,
    orthophosphate_mg_l numeric,
    nitrite_nitrogen_ug_l numeric,
    nitrate_nitrogen_mg_l numeric,
    ammonia_nitrogen_mg_l numeric,
    chemical_oxygen_demand_mg_l numeric,
    total_phosphorus_mg_l numeric,
    total_nitrogen_mg_l numeric,
    dissolved_total_organic_carbon_mg_l numeric,
    remarks text,
    PRIMARY KEY (station_code, sample_year, sample_month)
);

-- 按建表顺序读取 A 到 U 列。下面的 \copy 保持为一行。
\copy public.taihu_water_quality FROM 'data/taihu_water_quality.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8', NULL '/', FORCE_NULL (transparency_m, water_depth_m))

COMMIT;

SELECT
    station_code,
    COUNT(*) AS records,
    MIN(sample_year * 100 + sample_month) AS first_month,
    MAX(sample_year * 100 + sample_month) AS last_month
FROM public.taihu_water_quality
GROUP BY station_code
ORDER BY station_code;