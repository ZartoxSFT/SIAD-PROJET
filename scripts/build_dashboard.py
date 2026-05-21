from __future__ import annotations

import argparse
import html
from pathlib import Path
from typing import Any

from build_gold import DEFAULT_CONFIG_PATH, connect, read_db_properties


PROJECT_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUTPUT_PATH = PROJECT_ROOT / "dashboard" / "gold_dashboard.html"


def fetch_one(cursor, query: str) -> dict[str, Any]:
    cursor.execute(query)
    columns = [desc[0] for desc in cursor.description]
    row = cursor.fetchone()
    return dict(zip(columns, row)) if row else {}


def fetch_all(cursor, query: str) -> list[dict[str, Any]]:
    cursor.execute(query)
    columns = [desc[0] for desc in cursor.description]
    return [dict(zip(columns, row)) for row in cursor.fetchall()]


def fmt_number(value: Any, decimals: int = 0) -> str:
    if value is None:
        return "N/A"
    number = float(value)
    if decimals == 0:
        return f"{number:,.0f}".replace(",", " ")
    return f"{number:,.{decimals}f}".replace(",", " ").replace(".", ",")


def fmt_money(value: Any) -> str:
    return f"{fmt_number(value, 0)} EUR"


def fmt_pct(value: Any) -> str:
    return f"{fmt_number(value, 2)} %"


def max_value(rows: list[dict[str, Any]], key: str) -> float:
    values = [float(row[key] or 0) for row in rows]
    return max(values) if values else 0


def metric_card(label: str, value: str) -> str:
    return f"""
        <article class="metric">
            <span>{html.escape(label)}</span>
            <strong>{html.escape(value)}</strong>
        </article>
    """


def bar_list(rows: list[dict[str, Any]], label_key: str, value_key: str, value_formatter=fmt_money) -> str:
    maximum = max_value(rows, value_key)
    items = []
    for row in rows:
        value = float(row[value_key] or 0)
        width = 0 if maximum == 0 else max(3, (value / maximum) * 100)
        label = str(row[label_key] or "Non renseigne")
        items.append(
            f"""
            <li>
                <div class="bar-row">
                    <span>{html.escape(label)}</span>
                    <b>{html.escape(value_formatter(value))}</b>
                </div>
                <div class="bar-track"><div class="bar-fill" style="width: {width:.2f}%"></div></div>
            </li>
            """
        )
    return f"<ul class=\"bar-list\">{''.join(items)}</ul>"


def yearly_chart(rows: list[dict[str, Any]]) -> str:
    maximum = max_value(rows, "frais_reel_total")
    bars = []
    for row in rows:
        value = float(row["frais_reel_total"] or 0)
        height = 0 if maximum == 0 else max(8, (value / maximum) * 180)
        bars.append(
            f"""
            <div class="year-bar">
                <div class="year-value">{html.escape(fmt_money(value))}</div>
                <div class="column" style="height: {height:.2f}px"></div>
                <span>{html.escape(str(row["annee"]))}</span>
            </div>
            """
        )
    return f"<div class=\"year-chart\">{''.join(bars)}</div>"


def table(rows: list[dict[str, Any]], columns: list[tuple[str, str]], money_columns: set[str] | None = None) -> str:
    money_columns = money_columns or set()
    headers = "".join(f"<th>{html.escape(label)}</th>" for _, label in columns)
    body_rows = []
    for row in rows:
        cells = []
        for key, _ in columns:
            value = row.get(key)
            if key in money_columns:
                rendered = fmt_money(value)
            elif isinstance(value, float):
                rendered = fmt_number(value, 2)
            else:
                rendered = str(value if value is not None else "N/A")
            cells.append(f"<td>{html.escape(rendered)}</td>")
        body_rows.append(f"<tr>{''.join(cells)}</tr>")
    return f"<table><thead><tr>{headers}</tr></thead><tbody>{''.join(body_rows)}</tbody></table>"


def render_dashboard(data: dict[str, Any]) -> str:
    global_kpi = data["global"]
    cards = [
        ("Sinistres", fmt_number(global_kpi["nb_sinistres"])),
        ("Beneficiaires", fmt_number(global_kpi["nb_beneficiaires"])),
        ("Contrats", fmt_number(global_kpi["nb_contrats"])),
        ("Frais reels", fmt_money(global_kpi["frais_reel_total"])),
        ("Rembourse mutuelle", fmt_money(global_kpi["montant_rembourse_total"])),
        ("Reste a charge", fmt_money(global_kpi["reste_a_charge_total"])),
        ("Prise en charge", fmt_pct(global_kpi["taux_prise_en_charge_pct"])),
        ("Delai moyen", f"{fmt_number(global_kpi['delai_remboursement_moyen_jours'], 1)} jours"),
    ]

    return f"""<!doctype html>
<html lang="fr">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>Dashboard Gold SIAD</title>
    <style>
        :root {{
            --bg: #f6f7f2;
            --panel: #ffffff;
            --ink: #1c2520;
            --muted: #647067;
            --line: #d9ded5;
            --primary: #16615b;
            --primary-soft: #d7ebe7;
            --accent: #b45f2a;
            --accent-soft: #f3dfd0;
        }}
        * {{ box-sizing: border-box; }}
        body {{
            margin: 0;
            background: var(--bg);
            color: var(--ink);
            font-family: Segoe UI, Arial, sans-serif;
        }}
        header {{
            padding: 28px 40px 18px;
            border-bottom: 1px solid var(--line);
            background: #fbfcf8;
        }}
        header h1 {{
            margin: 0;
            font-size: 30px;
            font-weight: 750;
        }}
        header p {{
            margin: 8px 0 0;
            color: var(--muted);
            font-size: 15px;
        }}
        main {{
            padding: 26px 40px 42px;
            display: grid;
            gap: 24px;
        }}
        section {{
            display: grid;
            gap: 14px;
        }}
        h2 {{
            margin: 0;
            font-size: 20px;
        }}
        .metrics {{
            display: grid;
            grid-template-columns: repeat(4, minmax(150px, 1fr));
            gap: 12px;
        }}
        .metric {{
            background: var(--panel);
            border: 1px solid var(--line);
            border-radius: 8px;
            padding: 16px;
            min-height: 96px;
        }}
        .metric span {{
            display: block;
            color: var(--muted);
            font-size: 13px;
        }}
        .metric strong {{
            display: block;
            margin-top: 10px;
            font-size: 25px;
            line-height: 1.1;
        }}
        .grid-2 {{
            display: grid;
            grid-template-columns: minmax(0, 1fr) minmax(0, 1fr);
            gap: 18px;
        }}
        .panel {{
            background: var(--panel);
            border: 1px solid var(--line);
            border-radius: 8px;
            padding: 18px;
            min-width: 0;
        }}
        .year-chart {{
            display: flex;
            align-items: end;
            gap: 18px;
            min-height: 250px;
            padding-top: 24px;
        }}
        .year-bar {{
            flex: 1;
            display: grid;
            justify-items: center;
            gap: 8px;
            color: var(--muted);
            font-size: 13px;
        }}
        .year-value {{
            color: var(--ink);
            font-weight: 650;
            white-space: nowrap;
        }}
        .column {{
            width: 72%;
            background: linear-gradient(180deg, var(--primary), #63a49b);
            border-radius: 6px 6px 0 0;
        }}
        .bar-list {{
            list-style: none;
            margin: 0;
            padding: 0;
            display: grid;
            gap: 12px;
        }}
        .bar-row {{
            display: flex;
            justify-content: space-between;
            gap: 16px;
            font-size: 13px;
        }}
        .bar-row span {{
            overflow: hidden;
            text-overflow: ellipsis;
            white-space: nowrap;
        }}
        .bar-row b {{
            white-space: nowrap;
        }}
        .bar-track {{
            margin-top: 5px;
            height: 10px;
            background: var(--primary-soft);
            border-radius: 999px;
            overflow: hidden;
        }}
        .bar-fill {{
            height: 100%;
            background: var(--primary);
            border-radius: 999px;
        }}
        table {{
            width: 100%;
            border-collapse: collapse;
            font-size: 13px;
        }}
        th, td {{
            padding: 10px 8px;
            border-bottom: 1px solid var(--line);
            text-align: left;
            vertical-align: top;
        }}
        th {{
            color: var(--muted);
            font-weight: 650;
        }}
        footer {{
            color: var(--muted);
            font-size: 12px;
            padding-top: 8px;
        }}
        @media (max-width: 980px) {{
            header, main {{ padding-left: 20px; padding-right: 20px; }}
            .metrics {{ grid-template-columns: repeat(2, minmax(0, 1fr)); }}
            .grid-2 {{ grid-template-columns: 1fr; }}
        }}
        @media (max-width: 560px) {{
            .metrics {{ grid-template-columns: 1fr; }}
            header h1 {{ font-size: 24px; }}
        }}
    </style>
</head>
<body>
    <header>
        <h1>Dashboard Gold SIAD</h1>
        <p>Vue de pilotage construite depuis les vues KPI du schema gold.</p>
    </header>
    <main>
        <section>
            <h2>Vue generale</h2>
            <div class="metrics">{''.join(metric_card(label, value) for label, value in cards)}</div>
        </section>
        <section class="grid-2">
            <article class="panel">
                <h2>Evolution annuelle des frais reels</h2>
                {yearly_chart(data["annual"])}
            </article>
            <article class="panel">
                <h2>Top regions par frais reels</h2>
                {bar_list(data["regions"], "region", "frais_reel_total")}
            </article>
        </section>
        <section class="grid-2">
            <article class="panel">
                <h2>Top categories d'actes</h2>
                {bar_list(data["actes"], "categ_acte", "frais_reel_total")}
            </article>
            <article class="panel">
                <h2>Contrats par montant rembourse</h2>
                {bar_list(data["contrats"], "categ_formule", "montant_rembourse_total")}
            </article>
        </section>
        <section class="grid-2">
            <article class="panel">
                <h2>Tranches d'age</h2>
                {table(data["ages"], [("gp_age", "Tranche"), ("nb_sinistres", "Sinistres"), ("frais_reel_total", "Frais reels")], {"frais_reel_total"})}
            </article>
            <article class="panel">
                <h2>Qualite des rejets</h2>
                {table(data["rejets"], [("motif_rejet", "Motif"), ("nb_rejets", "Rejets"), ("taux_rejet_pct", "Taux")])}
            </article>
        </section>
        <footer>
            Genere depuis PostgreSQL avec scripts/build_dashboard.py.
        </footer>
    </main>
</body>
</html>
"""


def load_dashboard_data(config_path: Path) -> dict[str, Any]:
    config = read_db_properties(config_path)
    with connect(config) as connection:
        with connection.cursor() as cursor:
            return {
                "global": fetch_one(cursor, "SELECT * FROM gold.kpi_global;"),
                "annual": fetch_all(cursor, "SELECT * FROM gold.kpi_annuel ORDER BY annee;"),
                "regions": fetch_all(
                    cursor,
                    """
                    SELECT region, SUM(frais_reel_total) AS frais_reel_total
                    FROM gold.kpi_region
                    GROUP BY region
                    ORDER BY frais_reel_total DESC
                    LIMIT 10;
                    """,
                ),
                "actes": fetch_all(
                    cursor,
                    """
                    SELECT categ_acte, SUM(frais_reel_total) AS frais_reel_total
                    FROM gold.kpi_acte
                    GROUP BY categ_acte
                    ORDER BY frais_reel_total DESC
                    LIMIT 10;
                    """,
                ),
                "contrats": fetch_all(
                    cursor,
                    """
                    SELECT categ_formule, SUM(montant_rembourse_total) AS montant_rembourse_total
                    FROM gold.kpi_contrat
                    GROUP BY categ_formule
                    ORDER BY montant_rembourse_total DESC
                    LIMIT 10;
                    """,
                ),
                "ages": fetch_all(
                    cursor,
                    """
                    SELECT gp_age, SUM(nb_sinistres) AS nb_sinistres,
                           SUM(frais_reel_total) AS frais_reel_total
                    FROM gold.kpi_age
                    GROUP BY gp_age
                    ORDER BY MIN(age_id);
                    """,
                ),
                "rejets": fetch_all(
                    cursor,
                    """
                    SELECT motif_rejet, nb_rejets, taux_rejet_pct
                    FROM gold.kpi_rejets
                    ORDER BY nb_rejets DESC;
                    """,
                ),
            }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Generate the gold KPI dashboard.")
    parser.add_argument(
        "--config",
        type=Path,
        default=DEFAULT_CONFIG_PATH,
        help="Path to db.properties.",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=DEFAULT_OUTPUT_PATH,
        help="Output HTML file.",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    data = load_dashboard_data(args.config)
    html_content = render_dashboard(data)

    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(html_content, encoding="utf-8")
    print(f"Dashboard generated: {args.output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
