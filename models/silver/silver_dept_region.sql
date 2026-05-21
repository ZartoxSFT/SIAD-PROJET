{{ config(materialized = 'table', schema = 'silver') }}

with cleaned as (
    select
        left(lpad(trim("DEPARTMENTCODE"), 2, '0'), 2) as code_departement,
        case trim("DEPARTMENTCODE")
            when '07' then 'Ardeche'
            when '09' then 'Ariege'
            when '19' then 'Correze'
            when '29' then 'Finistere'
            when '38' then 'Isere'
            when '48' then 'Lozere'
            when '58' then 'Nievre'
            when '79' then 'Deux-Sevres'
            else trim("DEPARTMENTNAME")
        end as nom_departement,
        case
            when trim("REGIONCODE") ~ '^\d+$'
            then trim("REGIONCODE")::integer
        end as code_region,
        trim("REGIONNAME") as nom_region,
        trim("DEPARTMENTCODE") as code_departement_source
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
            order by code_departement_source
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
