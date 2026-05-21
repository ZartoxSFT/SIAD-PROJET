DROP TABLE IF EXISTS gold.age_dim CASCADE;

CREATE TABLE gold.age_dim AS
SELECT
    age AS age_id,
    CASE
        WHEN age BETWEEN 0 AND 2 THEN 'Nourrisson'
        WHEN age BETWEEN 3 AND 11 THEN 'Enfant'
        WHEN age BETWEEN 12 AND 14 THEN 'Pré-adolescent'
        WHEN age BETWEEN 15 AND 17 THEN 'Adolescent'
        WHEN age BETWEEN 18 AND 25 THEN 'Jeune adulte'
        WHEN age BETWEEN 26 AND 59 THEN 'Adulte'
        WHEN age >= 60 THEN 'Senior'
    END AS gp_age
FROM generate_series(0, 111) AS age;

ALTER TABLE gold.age_dim
ADD CONSTRAINT pk_age_dim PRIMARY KEY (age_id);
