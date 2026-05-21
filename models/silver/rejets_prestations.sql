{{ config(materialized = 'table', schema = 'silver') }}

{% set number_pattern = '^-?\\d+(\\.\\d+)?$' %}

with source as (
    select
        row_number() over () as ligne_source,
        "NUM_SINISTRE",
        "NUM_ADHESION",
        "ACTE",
        "DESIGNATION_ACTE",
        "NUM_BENEFICIAIRE",
        "NUM_BENEFICIAIRE_SINISTRE",
        "JOUR_DEBUT_SOINS",
        "MOIS_DEBUT_SOINS",
        "ANNEE_DEBUT_SOINS",
        "JOUR_PAIEMENT",
        "MOIS_PAIEMENT",
        "ANNEE_PAIEMENT",
        "FRAIS_REEL_ASSURE",
        "MONTANT_SECU",
        "MONTANT_REMBOURSE"
    from {{ source('bronze', 'bronze_prestations_sante') }}
),

typed as (
    select
        *,
        case when trim("NUM_SINISTRE") ~ '^\d+$' then trim("NUM_SINISTRE")::bigint end as num_sinistre_typed,
        case when trim("NUM_ADHESION") ~ '^\d+$' then trim("NUM_ADHESION")::integer end as num_adhesion_typed,
        case when trim("NUM_BENEFICIAIRE") ~ '^\d+$' then trim("NUM_BENEFICIAIRE")::integer end as num_beneficiaire_typed,
        case
            when trim("ANNEE_DEBUT_SOINS") ~ '^\d+$'
             and trim("MOIS_DEBUT_SOINS") ~ '^\d+$'
             and trim("JOUR_DEBUT_SOINS") ~ '^\d+$'
             and trim("ANNEE_DEBUT_SOINS")::integer between 1900 and 2099
             and trim("MOIS_DEBUT_SOINS")::integer between 1 and 12
             and trim("JOUR_DEBUT_SOINS")::integer between 1 and extract(day from (
                    date_trunc('month', make_date(trim("ANNEE_DEBUT_SOINS")::integer, trim("MOIS_DEBUT_SOINS")::integer, 1))
                    + interval '1 month - 1 day'
                 ))::integer
            then make_date(trim("ANNEE_DEBUT_SOINS")::integer, trim("MOIS_DEBUT_SOINS")::integer, trim("JOUR_DEBUT_SOINS")::integer)
        end as date_soins,
        case
            when trim("ANNEE_PAIEMENT") ~ '^\d+$'
             and trim("MOIS_PAIEMENT") ~ '^\d+$'
             and trim("JOUR_PAIEMENT") ~ '^\d+$'
             and trim("ANNEE_PAIEMENT")::integer between 1900 and 2099
             and trim("MOIS_PAIEMENT")::integer between 1 and 12
             and trim("JOUR_PAIEMENT")::integer between 1 and extract(day from (
                    date_trunc('month', make_date(trim("ANNEE_PAIEMENT")::integer, trim("MOIS_PAIEMENT")::integer, 1))
                    + interval '1 month - 1 day'
                 ))::integer
            then make_date(trim("ANNEE_PAIEMENT")::integer, trim("MOIS_PAIEMENT")::integer, trim("JOUR_PAIEMENT")::integer)
        end as date_remboursement,
        case when trim("FRAIS_REEL_ASSURE") ~ '{{ number_pattern }}' then trim("FRAIS_REEL_ASSURE")::numeric(12,2) end as frais_reel_assure_typed,
        case when trim("MONTANT_SECU") ~ '{{ number_pattern }}' then trim("MONTANT_SECU")::numeric(12,2) end as montant_secu_typed,
        case when trim("MONTANT_REMBOURSE") ~ '{{ number_pattern }}' then trim("MONTANT_REMBOURSE")::numeric(12,2) end as montant_rembourse_typed
    from source
),

detection as (
    select
        *,
        case
            when num_sinistre_typed is null then 'NUM_SINISTRE invalide'
            when num_adhesion_typed is null then 'NUM_ADHESION invalide'
            when num_beneficiaire_typed is null then 'NUM_BENEFICIAIRE invalide'
            when date_soins is null then 'DATE_SOINS invalide'
            when date_remboursement is null then 'DATE_REMBOURSEMENT invalide'
            when date_remboursement < date_soins then 'DATE_REMBOURSEMENT anterieure a DATE_SOINS'
            when frais_reel_assure_typed is null then 'FRAIS_REEL_ASSURE invalide'
            when montant_secu_typed is null then 'MONTANT_SECU invalide'
            when montant_rembourse_typed is null then 'MONTANT_REMBOURSE invalide'
            when frais_reel_assure_typed < 0 then 'FRAIS_REEL_ASSURE negatif'
            when montant_secu_typed < 0 then 'MONTANT_SECU negatif'
            when montant_rembourse_typed < 0 then 'MONTANT_REMBOURSE negatif'
        end as raison_rejet
    from typed
)

select
    ligne_source,
    "NUM_SINISTRE" as num_sinistre_source,
    "NUM_ADHESION" as num_adhesion_source,
    "NUM_BENEFICIAIRE" as num_beneficiaire_source,
    "NUM_BENEFICIAIRE_SINISTRE" as num_beneficiaire_sinistre_source,
    "ACTE" as acte_source,
    "DESIGNATION_ACTE" as designation_acte_source,
    "FRAIS_REEL_ASSURE" as frais_reel_assure_source,
    "MONTANT_SECU" as montant_secu_source,
    "MONTANT_REMBOURSE" as montant_rembourse_source,
    raison_rejet,
    current_timestamp as date_rejet
from detection
where raison_rejet is not null
