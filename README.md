# SIAD-PROJET

## Construire la couche gold

Le script `scripts/build_gold.py` lit la configuration dans `db.properties`,
verifie que les tables du schema `silver` existent, recree le schema `gold`,
puis execute `sql/gold.sql`.

```powershell
python scripts\build_gold.py
```

Options utiles :

```powershell
python scripts\build_gold.py --config db.properties --sql sql\gold.sql
python scripts\build_gold.py --no-drop
```

Tables silver requises :

- `silver_adhesion`
- `silver_beneficiaire`
- `silver_classification_cnn`
- `silver_dept_region`
- `silver_meteo`
- `silver_prestations`
