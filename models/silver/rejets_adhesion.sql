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
        EXERCICE_PAIEMENT,
        NUM_BENEFICIAIRE,
        TYPE_BENEFICIAIRE,
        DATE_NAISSANCE_BENEFICIAIRE,
        PRIMES_ACQUISES,
        PRIME_GARANTIE
    FROM {{ source('bronze', 'adhesion_detail') }}
),

typed AS (
    SELECT
        ligne_source,
        NUM_ADHESION_NORMALISE,
        NUM_BENEFICIAIRE_UNIQUE,
        EXERCICE_PAIEMENT,
        NUM_BENEFICIAIRE,
        TRIM(TYPE_BENEFICIAIRE) AS type_beneficiaire,
        CAST(PRIMES_ACQUISES AS NUMERIC(12,2)) AS primes_acquises,
        CASE
            WHEN TRIM(UPPER(PRIME_GARANTIE)) = 'OUI' THEN TRUE
            WHEN TRIM(UPPER(PRIME_GARANTIE)) = 'NON' THEN FALSE
            ELSE NULL
        END AS prime_garantie,
        -- Conversion des dates (retourne NULL si format invalide)
        TO_DATE(DATE_NAISSANCE_ASSURE,        'DD/MM/YYYY') AS date_naissance_assure,
        TO_DATE(DATE_NAISSANCE_BENEFICIAIRE,  'DD/MM/YYYY') AS date_naissance_beneficiaire
    FROM source
),

with_age AS (
    SELECT
        *,
        CASE
            WHEN date_naissance_beneficiaire IS NOT NULL AND EXERCICE_PAIEMENT IS NOT NULL
            THEN CAST(EXERCICE_PAIEMENT AS INTEGER)
                 - EXTRACT(YEAR FROM date_naissance_beneficiaire)::INTEGER
            ELSE NULL
        END AS age_beneficiaire
    FROM typed
),

analyse AS (
    SELECT
        ligne_source,
        CASE
            WHEN NUM_ADHESION_NORMALISE      IS NULL THEN 'NUM_ADHESION_NORMALISE manquant'
            WHEN NUM_BENEFICIAIRE_UNIQUE     IS NULL THEN 'NUM_BENEFICIAIRE_UNIQUE manquant'
            WHEN NUM_BENEFICIAIRE            IS NULL THEN 'NUM_BENEFICIAIRE manquant'
            WHEN EXERCICE_PAIEMENT           IS NULL THEN 'EXERCICE_PAIEMENT manquant'
            WHEN date_naissance_assure       IS NULL THEN 'DATE_NAISSANCE_ASSURE invalide'
            WHEN date_naissance_beneficiaire IS NULL THEN 'DATE_NAISSANCE_BENEFICIAIRE invalide'
            WHEN date_naissance_assure       > CURRENT_DATE THEN 'DATE_NAISSANCE_ASSURE dans le futur : ' || date_naissance_assure::TEXT
            WHEN date_naissance_beneficiaire > CURRENT_DATE THEN 'DATE_NAISSANCE_BENEFICIAIRE dans le futur : ' || date_naissance_beneficiaire::TEXT
            WHEN age_beneficiaire IS NOT NULL AND age_beneficiaire < 0 THEN 'Âge bénéficiaire négatif : ' || age_beneficiaire::TEXT
            WHEN primes_acquises < 0                                   THEN 'PRIMES_ACQUISES négatives : ' || primes_acquises::TEXT
            WHEN prime_garantie IS NULL                                THEN 'PRIME_GARANTIE invalide (ni OUI ni NON)'
            WHEN type_beneficiaire NOT IN ('AS', 'EN', 'CO')          THEN 'TYPE_BENEFICIAIRE inconnu : ' || COALESCE(type_beneficiaire, 'NULL')
            ELSE NULL
        END AS raison_rejet
    FROM with_age
)

SELECT
    ligne_source :: TEXT AS ligne_source,
    raison_rejet,
    CURRENT_TIMESTAMP       AS date_rejet
FROM analyse
WHERE raison_rejet IS NOT NULL
