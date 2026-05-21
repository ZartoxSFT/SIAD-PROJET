{{ config(materialized = 'table', schema = 'silver') }}

{% set number_pattern = '^-?\\d+(\\.\\d+)?$' %}

with source as (
    select
        "NUM_SINISTRE",
        "NUM_ADHESION",
        "ACTE",
        "DESIGNATION_ACTE",
        "LIBELLE_BAREME",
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
        case when trim("NUM_SINISTRE") ~ '^\d+$' then trim("NUM_SINISTRE")::bigint end as num_sinistre,
        case when trim("NUM_ADHESION") ~ '^\d+$' then trim("NUM_ADHESION")::integer end as num_adhesion,
        case when trim("NUM_BENEFICIAIRE") ~ '^\d+$' then trim("NUM_BENEFICIAIRE")::integer end as num_beneficiaire,
        case when trim("NUM_BENEFICIAIRE_SINISTRE") ~ '^\d+$' then trim("NUM_BENEFICIAIRE_SINISTRE")::integer end as num_beneficiaire_sinistre,
        nullif(trim("ACTE"), '') as acte,
        nullif(trim("DESIGNATION_ACTE"), '') as designation_acte,
        nullif(trim("LIBELLE_BAREME"), '') as libelle_bareme,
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
        case when trim("FRAIS_REEL_ASSURE") ~ '{{ number_pattern }}' then trim("FRAIS_REEL_ASSURE")::numeric(12,2) end as frais_reel_assure,
        case when trim("MONTANT_SECU") ~ '{{ number_pattern }}' then trim("MONTANT_SECU")::numeric(12,2) end as montant_secu,
        case when trim("MONTANT_REMBOURSE") ~ '{{ number_pattern }}' then trim("MONTANT_REMBOURSE")::numeric(12,2) end as montant_rembourse
    from source
),

valides as (
    select *
    from typed
    where num_sinistre is not null
      and num_adhesion is not null
      and num_beneficiaire is not null
      and num_beneficiaire_sinistre is not null
      and date_soins is not null
      and date_remboursement is not null
      and date_remboursement >= date_soins
      and frais_reel_assure >= 0
      and montant_secu >= 0
      and montant_rembourse >= 0
)

select *
from valides
