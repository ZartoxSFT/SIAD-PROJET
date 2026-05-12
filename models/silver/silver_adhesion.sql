{{
    config(
        materialized = 'table',
        schema       = 'silver'
    )
}}

WITH source AS (
    SELECT
        ROW_NUMBER() OVER () AS ligne_source,
        NUM_ADHESION_NORMALISE,
        NUM_BENEFICIAIRE_UNIQUE,
        DATE_NAISSANCE_ASSURE,
        CODE_POSTAL,
        EXERCICE_PAIEMENT,
        NUM_BENEFICIAIRE,
        TYPE_BENEFICIAIRE,
        DATE_NAISSANCE_BENEFICIAIRE,
        CODE_PROFESSION,
        CODE_PRODUIT,
        CODE_FRACTIONNEMENT,
        CODE_GARANTIE,
        FORMULE,
        PRIMES_ACQUISES,
        CODE_AGENT,
        CODE_REGION,
        PRIME_GARANTIE
    FROM {{ source('bronze', 'adhesion_detail') }}
),

typed AS (
    SELECT
        ligne_source,
        CAST(NUM_ADHESION_NORMALISE  AS INTEGER)      AS num_adhesion,
        CAST(NUM_BENEFICIAIRE_UNIQUE AS INTEGER)      AS num_beneficiaire_unique,
        TO_DATE(DATE_NAISSANCE_ASSURE,        'DD/MM/YYYY') AS date_naissance_assure,
        TRIM(CODE_POSTAL)                             AS code_postal,
        CAST(EXERCICE_PAIEMENT       AS INTEGER)      AS exercice_paiement,
        CAST(NUM_BENEFICIAIRE        AS INTEGER)      AS num_beneficiaire,
        TRIM(TYPE_BENEFICIAIRE)                       AS type_beneficiaire,
        TO_DATE(DATE_NAISSANCE_BENEFICIAIRE,  'DD/MM/YYYY') AS date_naissance_beneficiaire,
        TRIM(CODE_PROFESSION)                         AS code_profession,
        TRIM(CODE_PRODUIT)                            AS code_produit,
        TRIM(CODE_FRACTIONNEMENT)                     AS code_fractionnement,
        TRIM(CODE_GARANTIE)                           AS code_garantie,
        TRIM(FORMULE)                                 AS formule,
        CAST(PRIMES_ACQUISES         AS NUMERIC(12,2)) AS primes_acquises,
        CAST(CODE_AGENT              AS BIGINT)       AS code_agent,
        CAST(CODE_REGION             AS INTEGER)      AS code_region,
        CASE
            WHEN TRIM(UPPER(PRIME_GARANTIE)) = 'OUI' THEN TRUE
            WHEN TRIM(UPPER(PRIME_GARANTIE)) = 'NON' THEN FALSE
            ELSE NULL
        END                                           AS prime_garantie
    FROM source
),

with_age AS (
    SELECT
        *,
        -- Âge calculé par rapport à l'exercice de paiement
        (exercice_paiement
            - EXTRACT(YEAR FROM date_naissance_beneficiaire)::INTEGER
        ) AS age_beneficiaire
    FROM typed
),

valides AS (
    SELECT *
    FROM with_age
    WHERE num_adhesion                IS NOT NULL
      AND num_beneficiaire_unique     IS NOT NULL
      AND num_beneficiaire            IS NOT NULL
      AND exercice_paiement           IS NOT NULL
      AND date_naissance_assure       IS NOT NULL
      AND date_naissance_beneficiaire IS NOT NULL
      AND date_naissance_assure       <= CURRENT_DATE
      AND date_naissance_beneficiaire <= CURRENT_DATE
      AND age_beneficiaire            >= 0
      AND primes_acquises             >= 0
      AND prime_garantie              IS NOT NULL
      AND type_beneficiaire           IN ('AS', 'EN', 'CO')
),

-- Déduplication : une ligne par (adhésion, bénéficiaire, exercice)
deduped AS (
    SELECT DISTINCT ON (num_adhesion, num_beneficiaire, exercice_paiement)
        num_adhesion,
        num_beneficiaire_unique,
        date_naissance_assure,
        code_postal,
        exercice_paiement,
        num_beneficiaire,
        type_beneficiaire,
        date_naissance_beneficiaire,
        age_beneficiaire,
        code_profession,
        code_produit,
        code_fractionnement,
        code_garantie,
        formule,
        primes_acquises,
        code_agent,
        code_region,
        prime_garantie
    FROM valides
    ORDER BY num_adhesion, num_beneficiaire, exercice_paiement
)

SELECT * FROM deduped
