{{ config(materialized = 'table', schema = 'silver') }}

with source as (
    select
        "NUM_BENEFICIAIRE",
        "SEXE",
        "REGIME_SOCIAL"
    from {{ source('bronze', 'bronze_beneficiaire') }}
),

cleaned as (
    select
        case
            when trim("NUM_BENEFICIAIRE") ~ '^\d+$'
            then trim("NUM_BENEFICIAIRE")::integer
        end as num_beneficiaire,
        case
            when upper(trim("SEXE")) = 'M' then 'Homme'
            when upper(trim("SEXE")) = 'F' then 'Femme'
        end as sexe,
        nullif(upper(trim("REGIME_SOCIAL")), '') as regime_social,
        "SEXE" as sexe_source
    from source
)

select
    num_beneficiaire,
    sexe,
    regime_social
from cleaned
where num_beneficiaire is not null
  and sexe_source is not null
  and upper(trim(sexe_source)) in ('M', 'F')
