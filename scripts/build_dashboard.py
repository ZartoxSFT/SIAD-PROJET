from __future__ import annotations

import argparse
import html
from pathlib import Path
from typing import Any

from build_gold import DEFAULT_CONFIG_PATH, connect, read_db_properties


PROJECT_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUTPUT_PATH = PROJECT_ROOT / "dashboard" / "pulse_sante.html"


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


def vertical_bar_chart(rows: list[dict[str, Any]], label_key: str, value_key: str, value_formatter=fmt_money) -> str:
    maximum = max_value(rows, value_key)
    bars = []
    for row in rows:
        value = float(row[value_key] or 0)
        height = 0 if maximum == 0 else max(10, (value / maximum) * 210)
        label = str(row[label_key] or "Non renseigne")
        bars.append(
            f"""
            <div class="vbar" title="{html.escape(label)} - {html.escape(value_formatter(value))}">
                <span>{html.escape(value_formatter(value))}</span>
                <div style="height: {height:.2f}px"></div>
                <b>{html.escape(label)}</b>
            </div>
            """
        )
    return f"<div class=\"vbar-chart\">{''.join(bars)}</div>"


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


def donut_chart(rows: list[dict[str, Any]], label_key: str, value_key: str) -> str:
    total = sum(float(row[value_key] or 0) for row in rows)
    if total == 0:
        return "<div class=\"donut-wrap\"><div class=\"donut empty\"></div></div>"

    colors = ["#16615b", "#b45f2a", "#4a7c9b", "#85734d", "#7b5b8f", "#3f7d4c", "#9a4e55"]
    segments = []
    offset = 0.0
    legend_items = []
    for index, row in enumerate(rows[:7]):
        value = float(row[value_key] or 0)
        share = value / total * 100
        color = colors[index % len(colors)]
        segments.append(f"{color} {offset:.2f}% {offset + share:.2f}%")
        offset += share
        label = str(row[label_key] or "Non renseigne")
        legend_items.append(
            f"""
            <li>
                <span style="background: {color}"></span>
                <b>{html.escape(label)}</b>
                <em>{share:.1f}%</em>
            </li>
            """
        )

    return f"""
        <div class="donut-wrap">
            <div class="donut" style="background: conic-gradient({', '.join(segments)})">
                <strong>{fmt_number(total)}</strong>
                <small>sinistres</small>
            </div>
            <ul class="legend">{''.join(legend_items)}</ul>
        </div>
    """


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
    <title>Pulse Sante</title>
    <style>
        :root {{
            --bg: #f4f2ea;
            --panel: #ffffff;
            --ink: #1f2623;
            --muted: #66706b;
            --line: #d7d3c8;
            --primary: #16615b;
            --primary-soft: #d9ebe8;
            --accent: #b45f2a;
            --accent-soft: #f4dfcf;
            --blue: #4a7c9b;
        }}
        * {{ box-sizing: border-box; }}
        body {{
            margin: 0;
            background: var(--bg);
            color: var(--ink);
            font-family: Segoe UI, Arial, sans-serif;
        }}
        header {{
            padding: 30px 40px 22px;
            border-bottom: 1px solid var(--line);
            background: linear-gradient(135deg, #fbfbf5 0%, #e8f0ec 100%);
        }}
        .header-line {{
            display: flex;
            align-items: end;
            justify-content: space-between;
            gap: 20px;
        }}
        header h1 {{
            margin: 0;
            font-size: 34px;
            font-weight: 750;
        }}
        header p {{
            margin: 8px 0 0;
            color: var(--muted);
            font-size: 15px;
        }}
        .period-pill {{
            border: 1px solid var(--line);
            background: rgba(255, 255, 255, .72);
            border-radius: 999px;
            padding: 8px 13px;
            color: var(--muted);
            font-size: 13px;
            white-space: nowrap;
        }}
        nav {{
            display: flex;
            gap: 8px;
            flex-wrap: wrap;
            margin-top: 22px;
        }}
        nav button {{
            border: 1px solid var(--line);
            background: rgba(255, 255, 255, .76);
            color: var(--ink);
            border-radius: 999px;
            padding: 9px 14px;
            cursor: pointer;
            font: inherit;
        }}
        nav button.active {{
            background: var(--primary);
            color: #fff;
            border-color: var(--primary);
        }}
        main {{
            padding: 26px 40px 42px;
        }}
        .page {{
            display: none;
            gap: 24px;
        }}
        .page.active {{
            display: grid;
        }}
        .overview-page.active {{
            grid-template-columns: 1fr;
        }}
        .tempo-page.active {{
            grid-template-columns: 1.35fr .65fr;
            align-items: start;
        }}
        .territory-page.active {{
            grid-template-columns: .9fr 1.1fr;
            align-items: start;
        }}
        .acts-page.active {{
            grid-template-columns: 1fr 1fr;
            align-items: start;
        }}
        .quality-page.active {{
            grid-template-columns: .78fr 1.22fr;
            align-items: start;
        }}
        h2 {{
            margin: 0;
            font-size: 20px;
        }}
        h3 {{
            margin: 0 0 14px;
            font-size: 18px;
        }}
        .lede {{
            margin: 0;
            color: var(--muted);
            max-width: 760px;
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
            transition: transform .18s ease, box-shadow .18s ease;
        }}
        .metric:hover {{
            transform: translateY(-2px);
            box-shadow: 0 12px 28px rgba(31, 38, 35, .08);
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
        .wide {{
            grid-column: 1 / -1;
        }}
        .spotlight {{
            background: linear-gradient(135deg, #ffffff 0%, #eef5f1 100%);
            border-color: #c7d8d2;
        }}
        .compact-panel {{
            align-self: stretch;
        }}
        .rank-board {{
            display: grid;
            gap: 10px;
        }}
        .rank-item {{
            display: grid;
            grid-template-columns: 34px minmax(0, 1fr) auto;
            gap: 10px;
            align-items: center;
            padding: 11px 0;
            border-bottom: 1px solid var(--line);
        }}
        .rank-item:last-child {{
            border-bottom: 0;
        }}
        .rank-item i {{
            width: 28px;
            height: 28px;
            border-radius: 50%;
            display: grid;
            place-items: center;
            background: var(--accent-soft);
            color: var(--accent);
            font-style: normal;
            font-weight: 750;
            font-size: 12px;
        }}
        .rank-item span {{
            overflow: hidden;
            text-overflow: ellipsis;
            white-space: nowrap;
        }}
        .rank-item b {{
            white-space: nowrap;
        }}
        .quality-band {{
            display: grid;
            grid-template-columns: repeat(2, minmax(0, 1fr));
            gap: 12px;
        }}
        .quality-tile {{
            border: 1px solid var(--line);
            border-radius: 8px;
            padding: 14px;
            background: #fff8f2;
        }}
        .quality-tile span {{
            color: var(--muted);
            font-size: 12px;
        }}
        .quality-tile strong {{
            display: block;
            margin-top: 8px;
            font-size: 22px;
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
        .vbar-chart {{
            display: flex;
            align-items: end;
            gap: 12px;
            min-height: 300px;
            overflow-x: auto;
            padding-top: 20px;
        }}
        .vbar {{
            min-width: 82px;
            display: grid;
            justify-items: center;
            gap: 8px;
            font-size: 12px;
            color: var(--muted);
        }}
        .vbar span {{
            color: var(--ink);
            font-weight: 650;
            white-space: nowrap;
        }}
        .vbar div {{
            width: 34px;
            border-radius: 6px 6px 0 0;
            background: linear-gradient(180deg, var(--accent), #d49a6b);
        }}
        .vbar b {{
            max-width: 92px;
            overflow: hidden;
            text-overflow: ellipsis;
            white-space: nowrap;
            font-weight: 500;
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
        .donut-wrap {{
            display: grid;
            grid-template-columns: 240px minmax(0, 1fr);
            align-items: center;
            gap: 22px;
        }}
        .donut {{
            width: 220px;
            aspect-ratio: 1;
            border-radius: 50%;
            display: grid;
            place-items: center;
            position: relative;
        }}
        .donut::after {{
            content: "";
            position: absolute;
            width: 132px;
            aspect-ratio: 1;
            border-radius: 50%;
            background: var(--panel);
        }}
        .donut strong,
        .donut small {{
            z-index: 1;
        }}
        .donut strong {{
            align-self: end;
            font-size: 23px;
        }}
        .donut small {{
            align-self: start;
            color: var(--muted);
        }}
        .legend {{
            list-style: none;
            padding: 0;
            margin: 0;
            display: grid;
            gap: 10px;
        }}
        .legend li {{
            display: grid;
            grid-template-columns: 12px minmax(0, 1fr) auto;
            align-items: center;
            gap: 9px;
            font-size: 13px;
        }}
        .legend span {{
            width: 12px;
            aspect-ratio: 1;
            border-radius: 50%;
        }}
        .legend b {{
            overflow: hidden;
            text-overflow: ellipsis;
            white-space: nowrap;
        }}
        .legend em {{
            color: var(--muted);
            font-style: normal;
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
            .header-line {{ align-items: start; flex-direction: column; }}
            .metrics {{ grid-template-columns: repeat(2, minmax(0, 1fr)); }}
            .grid-2,
            .tempo-page.active,
            .territory-page.active,
            .acts-page.active,
            .quality-page.active {{ grid-template-columns: 1fr; }}
            .donut-wrap {{ grid-template-columns: 1fr; }}
        }}
        @media (max-width: 560px) {{
            .metrics {{ grid-template-columns: 1fr; }}
            header h1 {{ font-size: 24px; }}
        }}
    </style>
</head>
<body>
    <header>
        <div class="header-line">
            <div>
                <h1>Pulse Sante</h1>
                <p>Une lecture vivante des remboursements, des usages et des zones de friction.</p>
            </div>
            <div class="period-pill">2009 - 2011</div>
        </div>
        <nav aria-label="Navigation du dashboard">
            <button class="active" type="button" data-page-target="overview">Accueil</button>
            <button type="button" data-page-target="tempo">Le rythme des soins</button>
            <button type="button" data-page-target="territoires">Les territoires qui pesent</button>
            <button type="button" data-page-target="actes">Les actes qui tirent les couts</button>
            <button type="button" data-page-target="qualite">Les signaux faibles</button>
        </nav>
    </header>
    <main>
        <section class="page overview-page active" id="overview">
            <div>
                <h2>Accueil</h2>
            </div>
            <div class="metrics">{''.join(metric_card(label, value) for label, value in cards)}</div>
            <article class="panel wide spotlight">
                <h3>La pression financiere</h3>
                {yearly_chart(data["annual"])}
            </article>
        </section>
        <section class="page tempo-page" id="tempo">
            <article class="panel spotlight">
                <h2>Le rythme des soins</h2>
                {yearly_chart(data["annual"])}
            </article>
            <article class="panel compact-panel">
                <h2>Contrats sous tension</h2>
                {bar_list(data["contrats"], "categ_formule", "montant_rembourse_total")}
            </article>
        </section>
        <section class="page territory-page" id="territoires">
            <article class="panel compact-panel">
                <h2>Classement regional</h2>
                {bar_list(data["regions"], "region", "frais_reel_total")}
            </article>
            <article class="panel spotlight">
                <h2>Les territoires qui pesent</h2>
                {vertical_bar_chart(data["regions"], "region", "frais_reel_total")}
            </article>
        </section>
        <section class="page acts-page" id="actes">
            <article class="panel">
                <h2>Repartition des actes</h2>
                {donut_chart(data["actes"], "categ_acte", "nb_sinistres")}
            </article>
            <article class="panel spotlight">
                <h2>Les actes qui tirent les couts</h2>
                <div class="rank-board">
                    {''.join(f'<div class="rank-item"><i>{index}</i><span>{html.escape(str(row["categ_acte"]))}</span><b>{html.escape(fmt_money(row["frais_reel_total"]))}</b></div>' for index, row in enumerate(data["actes"][:8], 1))}
                </div>
            </article>
        </section>
        <section class="page quality-page" id="qualite">
            <article class="panel spotlight">
                <h2>Les signaux faibles</h2>
                <div class="quality-band">
                    <div class="quality-tile">
                        <span>Motifs observes</span>
                        <strong>{fmt_number(len(data["rejets"]))}</strong>
                    </div>
                    <div class="quality-tile">
                        <span>Premier motif</span>
                        <strong>{html.escape(str(data["rejets"][0]["motif_rejet"] if data["rejets"] else "N/A"))}</strong>
                    </div>
                </div>
            </article>
            <article class="panel">
                <h2>Detail des rejets</h2>
                {table(data["rejets"], [("motif_rejet", "Motif"), ("nb_rejets", "Rejets"), ("taux_rejet_pct", "Taux")])}
            </article>
            <article class="panel wide">
                <h2>Qui consomme le plus ?</h2>
                {table(data["ages"], [("gp_age", "Tranche"), ("nb_sinistres", "Sinistres"), ("frais_reel_total", "Frais reels")], {"frais_reel_total"})}
            </article>
        </section>
        <footer>
            Genere depuis PostgreSQL avec scripts/build_dashboard.py.
        </footer>
    </main>
    <script>
        const buttons = document.querySelectorAll("[data-page-target]");
        const pages = document.querySelectorAll(".page");

        buttons.forEach((button) => {{
            button.addEventListener("click", () => {{
                const target = button.dataset.pageTarget;
                buttons.forEach((item) => item.classList.toggle("active", item === button));
                pages.forEach((page) => page.classList.toggle("active", page.id === target));
            }});
        }});
    </script>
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
                    SELECT categ_acte,
                           SUM(nb_sinistres) AS nb_sinistres,
                           SUM(frais_reel_total) AS frais_reel_total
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
