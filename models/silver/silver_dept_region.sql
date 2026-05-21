{{ config(materialized = 'table', schema = 'silver') }}

with cleaned as (
    select
        trim("DEPARTMENTCODE") as code_departement,
        trim("DEPARTMENTNAME") as nom_departement,
        case
            when trim("REGIONCODE") ~ '^\d+$'
            then trim("REGIONCODE")::integer
        end as code_region,
        trim("REGIONNAME") as nom_region
    from {{ source('bronze', 'bronze_dept_region') }}
    where nullif(trim("DEPARTMENTCODE"), '') is not null
),

ranked as (
    select
        code_departement,
        nom_departement,
        code_region,
        nom_region,
        row_number() over (
            partition by code_departement
            order by code_departement
        ) as rang
    from cleaned
)

select
    code_departement,
    nom_departement,
    code_region,
    nom_region
from ranked
where rang = 1
