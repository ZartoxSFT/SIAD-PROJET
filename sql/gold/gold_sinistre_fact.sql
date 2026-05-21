DROP TABLE IF EXISTS gold.sinistre_fact CASCADE;
DROP TABLE IF EXISTS gold.rejets_sinistre_fact CASCADE;

CREATE TABLE gold.sinistre_fact AS
WITH adhesion_dedup AS (
    SELECT DISTINCT ON (num_adhesion, num_beneficiaire_unique, exercice_paiement)
        num_adhesion,
        num_beneficiaire_unique,
        exercice_paiement,
        code_postal,
        date_naissance_beneficiaire
    FROM silver.silver_adhesion
    ORDER BY num_adhesion, num_beneficiaire_unique, exercice_paiement
),

/* Première année d'adhésion par (num_adhesion, num_beneficiaire_unique)
   pour le calcul de l'ancienneté. */
anciennete_base AS (
    SELECT
        num_adhesion,
        num_beneficiaire_unique,
        MIN(exercice_paiement) AS premiere_annee_adhesion
    FROM silver.silver_adhesion
    GROUP BY num_adhesion, num_beneficiaire_unique
),

/* Jointure principale : chaque prestation enrichie avec les infos d'adhésion.
   LEFT JOIN pour conserver les prestations sans contrat correspondant (rejet). */
base AS (
    SELECT
        p.num_sinistre,
        p.num_beneficiaire_sinistre,
        p.acte,
        p.date_soins,
        p.date_remboursement,
        p.frais_reel_assure,
        p.montant_secu,
        p.montant_rembourse,
        p.num_adhesion,
        a.code_postal,
        a.date_naissance_beneficiaire,
        a.num_beneficiaire_unique,
        a.exercice_paiement,
        CASE
            WHEN a.num_adhesion IS NOT NULL THEN
                CONCAT(p.num_adhesion::text, '_', a.num_beneficiaire_unique, '_', a.exercice_paiement::text)
            ELSE NULL
        END AS c_id,
        CASE
            WHEN a.code_postal IS NOT NULL AND a.code_postal ~ '^[0-9]{1,5}$' THEN
                CASE
                    WHEN SUBSTRING(a.code_postal, 1, 2) IN ('97', '98') THEN SUBSTRING(a.code_postal, 1, 3)
                    ELSE SUBSTRING(a.code_postal, 1, 2)
                END
            ELSE NULL
        END AS code_dep,
        CASE
            WHEN a.date_naissance_beneficiaire IS NOT NULL AND p.date_soins IS NOT NULL THEN
                EXTRACT(YEAR FROM AGE(p.date_soins, a.date_naissance_beneficiaire))::integer
            ELSE NULL
        END AS age_id
    FROM silver.silver_prestations p
    LEFT JOIN adhesion_dedup a
        ON  p.num_adhesion                   = a.num_adhesion
        AND p.num_beneficiaire_sinistre::text = a.num_beneficiaire_unique
        AND p.date_soins IS NOT NULL
        AND EXTRACT(YEAR FROM p.date_soins)::int = a.exercice_paiement
),

/* Enrichissement : ancienneté, météo, existence dans les dimensions. */
enriched AS (
    SELECT
        b.*,
        CASE
            WHEN b.exercice_paiement IS NOT NULL AND an.premiere_annee_adhesion IS NOT NULL THEN
                b.exercice_paiement - an.premiere_annee_adhesion
            ELSE NULL
        END AS anciennete,
        m.temperature,
        bd.b_id   AS dim_b_id,
        ad.cp     AS dim_cp
    FROM base b
    LEFT JOIN anciennete_base an
        ON  b.num_adhesion         = an.num_adhesion
        AND b.num_beneficiaire_unique = an.num_beneficiaire_unique
    LEFT JOIN silver.silver_meteo m
        ON  b.code_dep    = m.code_departement
        AND b.date_soins  = m.date_meteo
    LEFT JOIN gold.beneficiaire_dim bd
        ON  b.num_beneficiaire_sinistre = bd.b_id
    LEFT JOIN gold.adresse_dim ad
        ON  b.code_postal IS NOT NULL
        AND b.code_postal ~ '^[0-9]{1,5}$'
        AND b.code_postal::integer = ad.cp
),

/* Classification : application des règles de rejet dans l'ordre de priorité. */
classified AS (
    SELECT
        *,
        CASE
            WHEN date_soins IS NULL OR date_remboursement IS NULL
                THEN 'date invalide'
            WHEN frais_reel_assure IS NULL OR montant_rembourse IS NULL
                THEN 'montant nul invalide'
            WHEN c_id IS NULL
                THEN 'contrat introuvable'
            WHEN dim_b_id IS NULL
                THEN 'beneficiaire introuvable'
            WHEN dim_cp IS NULL
                THEN 'adresse introuvable'
            WHEN age_id IS NULL OR age_id < 0 OR age_id > 111
                THEN 'age invalide'
            WHEN temperature IS NULL
                THEN 'meteo introuvable'
            WHEN frais_reel_assure < 0 OR montant_secu < 0 OR montant_rembourse < 0
                THEN 'montant negatif'
            ELSE NULL
        END AS motif_rejet
    FROM enriched
)

SELECT
    num_sinistre,
    num_beneficiaire_sinistre::integer                  AS b_id,
    code_postal::integer                                AS cp,
    age_id,
    acte::varchar                                       AS acte,
    c_id::varchar                                       AS c_id,
    date_soins,
    date_remboursement                                  AS date_remboursements,
    temperature::numeric,
    anciennete::integer,
    frais_reel_assure::numeric                          AS frais_reel,
    montant_secu::numeric,
    montant_rembourse::numeric
FROM classified
WHERE motif_rejet IS NULL;

ALTER TABLE gold.sinistre_fact
ADD CONSTRAINT fk_sinistre_beneficiaire  FOREIGN KEY (b_id)   REFERENCES gold.beneficiaire_dim (b_id),
ADD CONSTRAINT fk_sinistre_adresse       FOREIGN KEY (cp)      REFERENCES gold.adresse_dim (cp),
ADD CONSTRAINT fk_sinistre_age           FOREIGN KEY (age_id)  REFERENCES gold.age_dim (age_id),
ADD CONSTRAINT fk_sinistre_acte          FOREIGN KEY (acte)    REFERENCES gold.acte_dim (acte),
ADD CONSTRAINT fk_sinistre_contrat       FOREIGN KEY (c_id)    REFERENCES gold.contrat_dim (c_id),
ADD CONSTRAINT fk_sinistre_date_soins    FOREIGN KEY (date_soins)          REFERENCES gold.temps_dim (date_id),
ADD CONSTRAINT fk_sinistre_date_remb     FOREIGN KEY (date_remboursements) REFERENCES gold.temps_dim (date_id);

/* Table des rejets pour traçabilité. */
CREATE TABLE gold.rejets_sinistre_fact AS
WITH adhesion_dedup AS (
    SELECT DISTINCT ON (num_adhesion, num_beneficiaire_unique, exercice_paiement)
        num_adhesion,
        num_beneficiaire_unique,
        exercice_paiement,
        code_postal,
        date_naissance_beneficiaire
    FROM silver.silver_adhesion
    ORDER BY num_adhesion, num_beneficiaire_unique, exercice_paiement
),

base AS (
    SELECT
        p.num_sinistre,
        p.num_beneficiaire_sinistre,
        p.num_adhesion,
        p.acte,
        p.date_soins,
        p.date_remboursement,
        p.frais_reel_assure,
        p.montant_secu,
        p.montant_rembourse,
        a.code_postal,
        a.date_naissance_beneficiaire,
        a.num_beneficiaire_unique,
        a.exercice_paiement,
        CASE
            WHEN a.num_adhesion IS NOT NULL THEN
                CONCAT(p.num_adhesion::text, '_', a.num_beneficiaire_unique, '_', a.exercice_paiement::text)
            ELSE NULL
        END AS c_id,
        CASE
            WHEN a.code_postal IS NOT NULL AND a.code_postal ~ '^[0-9]{1,5}$' THEN
                CASE
                    WHEN SUBSTRING(a.code_postal, 1, 2) IN ('97', '98') THEN SUBSTRING(a.code_postal, 1, 3)
                    ELSE SUBSTRING(a.code_postal, 1, 2)
                END
            ELSE NULL
        END AS code_dep,
        CASE
            WHEN a.date_naissance_beneficiaire IS NOT NULL AND p.date_soins IS NOT NULL THEN
                EXTRACT(YEAR FROM AGE(p.date_soins, a.date_naissance_beneficiaire))::integer
            ELSE NULL
        END AS age_id
    FROM silver.silver_prestations p
    LEFT JOIN adhesion_dedup a
        ON  p.num_adhesion                   = a.num_adhesion
        AND p.num_beneficiaire_sinistre::text = a.num_beneficiaire_unique
        AND p.date_soins IS NOT NULL
        AND EXTRACT(YEAR FROM p.date_soins)::int = a.exercice_paiement
),

enriched AS (
    SELECT
        b.*,
        m.temperature,
        bd.b_id   AS dim_b_id,
        ad.cp     AS dim_cp
    FROM base b
    LEFT JOIN anciennete_base an
        ON  b.num_adhesion            = an.num_adhesion
        AND b.num_beneficiaire_unique = an.num_beneficiaire_unique
    LEFT JOIN silver.silver_meteo m
        ON  b.code_dep   = m.code_departement
        AND b.date_soins = m.date_meteo
    LEFT JOIN gold.beneficiaire_dim bd
        ON  b.num_beneficiaire_sinistre = bd.b_id
    LEFT JOIN gold.adresse_dim ad
        ON  b.code_postal IS NOT NULL
        AND b.code_postal ~ '^[0-9]{1,5}$'
        AND b.code_postal::integer = ad.cp
),

classified AS (
    SELECT
        *,
        CASE
            WHEN date_soins IS NULL OR date_remboursement IS NULL
                THEN 'date invalide'
            WHEN frais_reel_assure IS NULL OR montant_rembourse IS NULL
                THEN 'montant nul invalide'
            WHEN c_id IS NULL
                THEN 'contrat introuvable'
            WHEN dim_b_id IS NULL
                THEN 'beneficiaire introuvable'
            WHEN dim_cp IS NULL
                THEN 'adresse introuvable'
            WHEN age_id IS NULL OR age_id < 0 OR age_id > 111
                THEN 'age invalide'
            WHEN temperature IS NULL
                THEN 'meteo introuvable'
            WHEN frais_reel_assure < 0 OR montant_secu < 0 OR montant_rembourse < 0
                THEN 'montant negatif'
            ELSE NULL
        END AS motif_rejet
    FROM enriched
)

SELECT
    num_sinistre,
    num_adhesion,
    num_beneficiaire_sinistre,
    acte,
    date_soins,
    date_remboursement,
    frais_reel_assure,
    montant_secu,
    montant_rembourse,
    motif_rejet,
    NOW()::timestamp AS date_rejet
FROM classified
WHERE motif_rejet IS NOT NULL;
