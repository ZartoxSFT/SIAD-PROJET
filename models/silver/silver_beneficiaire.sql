{{
    config(
        materialized = 'table',
        schema       = 'silver'
    )
}}

WITH source AS (
    SELECT
        ROW_NUMBER() OVER () AS ligne_source,
        NUM_BENEFICIAIRE,
        SEXE,
        REGIME_SOCIAL
    FROM {{ source('bronze', 'beneficiaire') }}
),

cleaned AS (
    SELECT
        ligne_source,
        CAST(NUM_BENEFICIAIRE AS INTEGER) AS num_beneficiaire,
        CASE
            WHEN TRIM(UPPER(SEXE)) IN ('M', 'H', 'HOMME') THEN 'Homme'
            WHEN TRIM(UPPER(SEXE)) IN ('F', 'FEMME')      THEN 'Femme'
            ELSE NULL
        END                                AS sexe,
        TRIM(UPPER(REGIME_SOCIAL))         AS regime_social
    FROM source
),

-- Seules les lignes valides passent en Silver
valides AS (
    SELECT *
    FROM cleaned
    WHERE num_beneficiaire IS NOT NULL
      AND sexe             IS NOT NULL
      AND regime_social    IS NOT NULL
      AND regime_social    IN ('G', 'A', 'L')   -- codes régimes connus
),

-- Déduplication : on garde une seule ligne par bénéficiaire
deduped AS (
    SELECT DISTINCT ON (num_beneficiaire)
        num_beneficiaire,
        sexe,
        regime_social
    FROM valides
    ORDER BY num_beneficiaire
)

SELECT * FROM deduped
