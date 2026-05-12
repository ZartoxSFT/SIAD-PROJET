{{
    config(
        materialized = 'table',
        schema       = 'silver'
    )
}}

WITH source AS (
    SELECT
        ROW_NUMBER() OVER () AS ligne_source,
        date,
        departement,
        tempmin,
        tempmax,
        ventmax,
        precip
    FROM {{ source('bronze', 'meteo_by_dep') }}
),

cleaned AS (
    SELECT
        CAST(date          AS DATE)          AS date_meteo,
        TRIM(departement)                    AS code_departement,
        CAST(tempmin       AS NUMERIC(6,2))  AS temp_min,
        CAST(tempmax       AS NUMERIC(6,2))  AS temp_max,
        CAST(ventmax       AS NUMERIC(8,2))  AS vent_max,
        CAST(precip        AS NUMERIC(8,4))  AS precipitation
    FROM source
    WHERE date        IS NOT NULL
      AND departement IS NOT NULL
),

valides AS (
    SELECT *
    FROM cleaned
    WHERE date_meteo    <= CURRENT_DATE
      AND temp_min      <= temp_max         -- cohérence température
      AND vent_max      >= 0
      AND precipitation >= 0
),

deduped AS (
    SELECT DISTINCT ON (date_meteo, code_departement)
        date_meteo,
        code_departement,
        temp_min,
        temp_max,
        vent_max,
        precipitation
    FROM valides
    ORDER BY date_meteo, code_departement
)

SELECT * FROM deduped
