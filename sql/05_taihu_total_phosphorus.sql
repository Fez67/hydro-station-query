\set ON_ERROR_STOP on

BEGIN;

CREATE TABLE public.taihu_total_phosphorus (
    station_code text NOT NULL,
    sample_year smallint NOT NULL,
    sample_month smallint NOT NULL,
    total_phosphorus_raw text NOT NULL,
    total_phosphorus_mg_l numeric GENERATED ALWAYS AS (
        total_phosphorus_raw::numeric
    ) STORED,
    unit text NOT NULL CHECK (unit = 'mg/L'),
    quality_flag text NOT NULL
        CHECK (quality_flag IN ('unmarked', 'outlier', 'extreme')),
    source_workbook text NOT NULL,
    source_cell text NOT NULL,
    PRIMARY KEY (station_code, sample_year, sample_month),
    FOREIGN KEY (station_code, sample_year, sample_month)
        REFERENCES public.taihu_water_quality (station_code, sample_year, sample_month)
);

\copy public.taihu_total_phosphorus (station_code, sample_year, sample_month, total_phosphorus_raw, unit, quality_flag, source_workbook, source_cell) FROM 'data/taihu_total_phosphorus.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')

COMMIT;

SELECT quality_flag, COUNT(*) AS records
FROM public.taihu_total_phosphorus
GROUP BY quality_flag
ORDER BY quality_flag;