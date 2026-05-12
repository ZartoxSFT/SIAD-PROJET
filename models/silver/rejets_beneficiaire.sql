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

analyse AS (
    SELECT
        ligne_source,
        NUM_BENEFICIAIRE,
        SEXE,
        REGIME_SOCIAL,
        -- Détermination de la première raison de rejet
        CASE
            WHEN NUM_BENEFICIAIRE IS NULL
                THEN 'NUM_BENEFICIAIRE manquant'
            WHEN TRIM(UPPER(SEXE)) NOT IN ('M', 'H', 'HOMME', 'F', 'FEMME') OR SEXE IS NULL
                THEN 'SEXE invalide : ' || COALESCE(QUOTE_LITERAL(TRIM(SEXE)), 'NULL')
            WHEN REGIME_SOCIAL IS NULL
                THEN 'REGIME_SOCIAL manquant'
            WHEN TRIM(UPPER(REGIME_SOCIAL)) NOT IN ('G', 'A', 'L')
                THEN 'REGIME_SOCIAL inconnu : ' || COALESCE(QUOTE_LITERAL(TRIM(REGIME_SOCIAL)), 'NULL')
            ELSE NULL
        END AS raison_rejet
    FROM source
)

SELECT
    ligne_source :: TEXT AS ligne_source,
    raison_rejet,
    CURRENT_TIMESTAMP       AS date_rejet
FROM analyse
WHERE raison_rejet IS NOT NULL
