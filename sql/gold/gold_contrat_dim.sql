DROP TABLE IF EXISTS gold.contrat_dim CASCADE;

CREATE TABLE gold.contrat_dim AS
WITH adhesion AS (
    SELECT
        CONCAT(num_adhesion, '_', num_beneficiaire_unique, '_', exercice_paiement) AS c_id,
        CASE
            WHEN formule = 'TM+   specifique' THEN 'TM+ specifique'
            ELSE formule
        END AS formule,
        CASE
            WHEN formule = 'Confort' THEN 'Confort'
            WHEN formule = 'Confort specifique' THEN 'Confort spécifique'
            WHEN formule = 'Privilege' THEN 'Privilège'
            WHEN formule = 'Privilege specifique' THEN 'Privilège spécifique'
            WHEN formule = 'TM+' THEN 'TM+'
            WHEN formule = 'TM+   specifique' THEN 'TM+ spécifique'
            WHEN formule = 'TM+ specifique' THEN 'TM+ spécifique'
            ELSE formule
        END AS categ_formule,
        type_beneficiaire,
        code_profession
    FROM silver.silver_adhesion
    WHERE num_adhesion IS NOT NULL
      AND num_beneficiaire_unique IS NOT NULL
      AND exercice_paiement IS NOT NULL
)

SELECT
    a.c_id::varchar AS c_id,
    a.formule::varchar AS formule,
    a.categ_formule::varchar AS categ_formule,
    a.type_beneficiaire::varchar AS type_beneficiaire,
    c.categorie::varchar AS categ_profession,
    c.famille_metier::varchar AS famille_profession,
    c.intitule::varchar AS libelle_profession
FROM adhesion a
LEFT JOIN silver.silver_classification_cnn c
    ON a.code_profession = c.code_profession;

ALTER TABLE gold.contrat_dim
ADD CONSTRAINT pk_contrat_dim PRIMARY KEY (c_id);
