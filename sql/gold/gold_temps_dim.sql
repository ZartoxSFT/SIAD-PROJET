DROP TABLE IF EXISTS gold.temps_dim CASCADE;

CREATE TABLE gold.temps_dim AS
SELECT
    d::date AS date_id,
    EXTRACT(YEAR FROM d)::int AS annee,
    ('T' || EXTRACT(QUARTER FROM d)::int)::varchar AS trimestre,
    TO_CHAR(d, 'TMMonth')::varchar AS mois,
    CASE
        WHEN EXTRACT(MONTH FROM d)::int IN (12, 1, 2) THEN 'Hiver'
        WHEN EXTRACT(MONTH FROM d)::int IN (3, 4, 5) THEN 'Printemps'
        WHEN EXTRACT(MONTH FROM d)::int IN (6, 7, 8) THEN 'Été'
        WHEN EXTRACT(MONTH FROM d)::int IN (9, 10, 11) THEN 'Automne'
    END::varchar AS saison,
    EXTRACT(DAY FROM d)::int AS num_jour_mois,
    TO_CHAR(d, 'TMDay')::varchar AS jour
FROM generate_series(
    DATE '2009-01-01',
    DATE '2013-01-04',
    INTERVAL '1 day'
) AS d;

ALTER TABLE gold.temps_dim
ADD CONSTRAINT pk_temps_dim PRIMARY KEY (date_id);
