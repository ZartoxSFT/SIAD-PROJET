{{
    config(
        materialized = 'table',
        schema       = 'silver'
    )
}}

WITH source AS (
    SELECT
        ROW_NUMBER() OVER () AS ligne_source,
        DEPARTMENTCODE,
        DEPARTMENTNAME,
        REGIONCODE,
        REGIONNAME
    FROM {{ source('bronze', 'dept_region') }}
),

cleaned AS (
    SELECT
        TRIM(DEPARTMENTCODE)            AS code_departement,
        TRIM(DEPARTMENTNAME)            AS nom_departement,
        CAST(REGIONCODE AS INTEGER)     AS code_region,
        TRIM(REGIONNAME)                AS nom_region
    FROM source
    WHERE DEPARTMENTCODE IS NOT NULL
      AND REGIONCODE     IS NOT NULL
),

deduped AS (
    SELECT DISTINCT ON (code_departement)
        code_departement,
        nom_departement,
        code_region,
        nom_region
    FROM cleaned
    ORDER BY code_departement
)

SELECT * FROM deduped
