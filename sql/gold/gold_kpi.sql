/* KPI views for the gold layer.

   These views are designed as a dashboard-ready semantic layer on top of the
   validated star schema. They intentionally keep the source facts untouched.
*/

CREATE OR REPLACE VIEW gold.kpi_global AS
SELECT
    COUNT(*)::bigint AS nb_sinistres,
    COUNT(DISTINCT b_id)::bigint AS nb_beneficiaires,
    COUNT(DISTINCT c_id)::bigint AS nb_contrats,
    COUNT(DISTINCT acte)::bigint AS nb_actes,
    SUM(frais_reel)::numeric(18, 2) AS frais_reel_total,
    SUM(montant_secu)::numeric(18, 2) AS montant_secu_total,
    SUM(montant_rembourse)::numeric(18, 2) AS montant_rembourse_total,
    SUM(frais_reel - montant_secu - montant_rembourse)::numeric(18, 2) AS reste_a_charge_total,
    ROUND((SUM(montant_secu + montant_rembourse) / NULLIF(SUM(frais_reel), 0)) * 100, 2) AS taux_prise_en_charge_pct,
    ROUND((SUM(montant_rembourse) / NULLIF(SUM(frais_reel), 0)) * 100, 2) AS taux_remboursement_mutuelle_pct,
    ROUND(AVG(date_remboursements - date_soins), 2) AS delai_remboursement_moyen_jours
FROM gold.sinistre_fact;

CREATE OR REPLACE VIEW gold.kpi_annuel AS
SELECT
    t.annee,
    COUNT(*)::bigint AS nb_sinistres,
    COUNT(DISTINCT f.b_id)::bigint AS nb_beneficiaires,
    SUM(f.frais_reel)::numeric(18, 2) AS frais_reel_total,
    SUM(f.montant_secu)::numeric(18, 2) AS montant_secu_total,
    SUM(f.montant_rembourse)::numeric(18, 2) AS montant_rembourse_total,
    SUM(f.frais_reel - f.montant_secu - f.montant_rembourse)::numeric(18, 2) AS reste_a_charge_total,
    ROUND((SUM(f.montant_secu + f.montant_rembourse) / NULLIF(SUM(f.frais_reel), 0)) * 100, 2) AS taux_prise_en_charge_pct,
    ROUND(AVG(f.date_remboursements - f.date_soins), 2) AS delai_remboursement_moyen_jours
FROM gold.sinistre_fact f
JOIN gold.temps_dim t
    ON f.date_soins = t.date_id
GROUP BY t.annee;

CREATE OR REPLACE VIEW gold.kpi_region AS
SELECT
    COALESCE(a.region, 'Non renseigne') AS region,
    COALESCE(a.departement, 'Non renseigne') AS departement,
    COUNT(*)::bigint AS nb_sinistres,
    COUNT(DISTINCT f.b_id)::bigint AS nb_beneficiaires,
    SUM(f.frais_reel)::numeric(18, 2) AS frais_reel_total,
    SUM(f.montant_rembourse)::numeric(18, 2) AS montant_rembourse_total,
    SUM(f.frais_reel - f.montant_secu - f.montant_rembourse)::numeric(18, 2) AS reste_a_charge_total,
    ROUND((SUM(f.montant_secu + f.montant_rembourse) / NULLIF(SUM(f.frais_reel), 0)) * 100, 2) AS taux_prise_en_charge_pct
FROM gold.sinistre_fact f
JOIN gold.adresse_dim a
    ON f.cp = a.cp
GROUP BY COALESCE(a.region, 'Non renseigne'), COALESCE(a.departement, 'Non renseigne');

CREATE OR REPLACE VIEW gold.kpi_acte AS
SELECT
    a.categ_acte,
    a.acte,
    a.designation_acte,
    COUNT(*)::bigint AS nb_sinistres,
    COUNT(DISTINCT f.b_id)::bigint AS nb_beneficiaires,
    SUM(f.frais_reel)::numeric(18, 2) AS frais_reel_total,
    SUM(f.montant_rembourse)::numeric(18, 2) AS montant_rembourse_total,
    ROUND(AVG(f.frais_reel), 2) AS frais_reel_moyen,
    ROUND(AVG(f.montant_rembourse), 2) AS montant_rembourse_moyen
FROM gold.sinistre_fact f
JOIN gold.acte_dim a
    ON f.acte = a.acte
GROUP BY a.categ_acte, a.acte, a.designation_acte;

CREATE OR REPLACE VIEW gold.kpi_contrat AS
SELECT
    c.formule,
    c.categ_formule,
    c.type_beneficiaire,
    COALESCE(c.categ_profession, 'Non renseigne') AS categ_profession,
    COALESCE(c.famille_profession, 'Non renseigne') AS famille_profession,
    COUNT(*)::bigint AS nb_sinistres,
    COUNT(DISTINCT f.b_id)::bigint AS nb_beneficiaires,
    COUNT(DISTINCT f.c_id)::bigint AS nb_contrats,
    SUM(f.frais_reel)::numeric(18, 2) AS frais_reel_total,
    SUM(f.montant_rembourse)::numeric(18, 2) AS montant_rembourse_total,
    ROUND((SUM(f.montant_secu + f.montant_rembourse) / NULLIF(SUM(f.frais_reel), 0)) * 100, 2) AS taux_prise_en_charge_pct
FROM gold.sinistre_fact f
JOIN gold.contrat_dim c
    ON f.c_id = c.c_id
GROUP BY c.formule, c.categ_formule, c.type_beneficiaire,
         COALESCE(c.categ_profession, 'Non renseigne'),
         COALESCE(c.famille_profession, 'Non renseigne');

CREATE OR REPLACE VIEW gold.kpi_age AS
SELECT
    a.gp_age,
    f.age_id,
    COUNT(*)::bigint AS nb_sinistres,
    COUNT(DISTINCT f.b_id)::bigint AS nb_beneficiaires,
    SUM(f.frais_reel)::numeric(18, 2) AS frais_reel_total,
    SUM(f.montant_rembourse)::numeric(18, 2) AS montant_rembourse_total,
    ROUND(AVG(f.frais_reel), 2) AS frais_reel_moyen
FROM gold.sinistre_fact f
JOIN gold.age_dim a
    ON f.age_id = a.age_id
GROUP BY a.gp_age, f.age_id;

CREATE OR REPLACE VIEW gold.kpi_rejets AS
WITH volumes AS (
    SELECT COUNT(*)::numeric AS total_lignes
    FROM (
        SELECT num_sinistre FROM gold.sinistre_fact
        UNION ALL
        SELECT num_sinistre FROM gold.rejets_sinistre_fact
    ) all_rows
)
SELECT
    r.motif_rejet,
    COUNT(*)::bigint AS nb_rejets,
    ROUND((COUNT(*)::numeric / NULLIF(v.total_lignes, 0)) * 100, 2) AS taux_rejet_pct
FROM gold.rejets_sinistre_fact r
CROSS JOIN volumes v
GROUP BY r.motif_rejet, v.total_lignes;
