"""The evaluation page: python page.py out_dir (after draw.py, context.py and shapes.py)."""
import html
import json
import sys
from pathlib import Path

from PIL import Image

OUT = Path(sys.argv[1])
esc = html.escape


def img(name, alt, k=1.15 / 2):
    f = next(OUT.glob(name + ".*"))
    w, h = Image.open(f).size
    return f'<img src="{f.name}" width="{round(w * k)}" height="{round(h * k)}" alt="{esc(alt)}">'


def pair(key, nows, news, note=""):
    a = "".join(img(f"{key}-now{i + 1}", t) for i, t in enumerate(nows))
    b = "".join(img(f"{key}-{i + 1}", t) for i, t in enumerate(news))
    return f'<div class="pair"><figure><figcaption>Today</figcaption><div class="tips">{a}</div></figure><figure><figcaption class="new">Proposed</figcaption><div class="tips">{b}</div></figure></div>' + (f'<p class="note">{note}</p>' if note else "")


TYPES = [
    ("person", "Person", "Every name, everywhere: foes, killers, companions, raiders, grudges, guildmates, allies.",
     "Faction crest, name in class color, level, race and class, guild. Then what is between you: kills both ways or runs together, and when and where you last met. A grudge shows as a line of its own.",
     pair("person", ["Bainekx by the name", "Bainekx by the row", "Danika in the dungeon record"], ["Bainekx, proposed", "Danika, proposed"],
          "The first two are the same foe on the same page, once by the name and once by the row. Companions today give only a class.")),
    ("place", "Place", "Dungeon and raid cards, zones in My Lands and Travels, battleground cards.",
     "The book's emblem, name, where it is and its levels. Then your figures, then how much of it is done and what is left.",
     pair("place", ["Blackrock Spire today"], ["Blackrock Spire, proposed"],
          "The 15 boss counts go. They stay on the dungeon's own Bosses tab, one click away. The tooltip says what the card can't: Solakar is the only boss you haven't killed.")),
    ("outing", "Outing", "Runs, raid nights, battleground matches, campaigns, calendar days, deeds.",
     "Where, when and how it ended. Then time, bosses, deaths and party, then the best three things that came of it.",
     pair("outing", ["Scholomance run today"], ["Scholomance run, proposed"],
          "The note about estimated times becomes the word \u201cabout\u201d. The full list of drops and feats is on the run itself.")),
    ("loot", "Loot", "Every drop, wherever it shows.",
     "The game's own item text first, untouched. Then who dropped it and when, then the rolls as bars with the winner in gold. Need rolls are named. When nobody needed, the top four greeds are named and the rest counted.",
     pair("loot", ["Eternium Lockbox today"], ["Starshaper Vestments, proposed", "Eternium Lockbox, proposed"],
          "The item text is a placeholder here, because only the game can draw it. In game you see the full item as usual. If your own roll is outside the top four, it takes the fourth line. A boss's list of all its drops keeps the layout you asked for this week.")),
    ("figure", "Figure", "Totals, bars, hours, chart points, percentages.",
     "What is counted, the total, then who or what it is made of, with a bar and a share for each.",
     pair("figure", ["Time inside, from the dungeons thread"], ["Time inside, proposed", "An hour, proposed"],
          "\u201cTime inside\u201d is the new who-contributed tooltip the dungeons thread has just built. It can take this look later without touching its numbers.")),
    ("honour", "Honor", "Laurels, medals, feats, kill streaks.",
     "Emblem, name in its tier color, how to earn it. Then times earned and the latest, or a bar to the next one.",
     pair("honour", ["Slayer today"], ["Runaway, proposed", "Slayer, proposed"])),
    ("control", "Control", "Buttons, tabs, sort headings, toggles.",
     "The name and one line on what it does. If it is grey, why, and how to turn it on. No emblem and no figures.",
     pair("control", ["Nothing today"], ["Grey Guild tab, proposed", "Sort heading, proposed"])),
]

HAVE = [
    ("Campaigns", "Names, kill rows, dungeon deeds, Share, Replay, bookmark, footer tabs",
     "Bluey Vitruvius / Level 57 Rogue / &lt;Sanguine Reign&gt; / Slain this campaign: once / Click to set a waypoint here", "Person, Outing, Control",
     "\u201cFirst blood\u201d sits under the click hint. Buttons use the plain edge."),
    ("Grudges", "Names only", "Nistasya Blaster / Level 36 Human Warlock / Slain no times \u00b7 fell once \u00b7 settled no times / Last seen: Desolace, an hour ago", "Person",
     "Plain edge, no crest, and a figure line that reads as a sentence. The last-seen line and the reason for the grudge stay."),
    ("Ledger: Tally and Records", "Every row, streak medal and laurel", "Kills avenged / Kills that avenged your own fresh death.", "Figure, Honor",
     "Good explanations. Most could also show this month against last, as Kill-death ratio already does."),
    ("Ledger: Foes", "Names, rows and cards", "Bainekx Execute / Lethality slew them: three times / They slew Lethality: once", "Person", "Same foe, two different tooltips on one page."),
    ("Ledger: Hours", "24 hour bars, calendar days", "7 PM \u2013 8 PM / The busiest hour / Slain: 6 / Share of your kills: 18%", "Figure, Outing", "Already close to the standard."),
    ("Ledger: Lands and Travels", "Zone rows, dungeon marks", "Felwood / 1 slain, 5 fallen / Best streak here: 1", "Place", "Plain edge, and it repeats the row it sits on."),
    ("Ledger: Wilds", "Causes, hours, zones", "Carnivorous Weed / Killed all six characters once / Derelect: 1", "Figure", "Wrong wording: one character died, not all six."),
    ("Battlegrounds", "Laurels on the summary, queue times, Share, Replay", "Runaway / Rare laurel, Arathi Basin / Earned: 4 times / Latest: Dec 18", "Honor, Figure, Control", "The laurel tooltip is the best one in the book. The standard grew from it."),
    ("Dungeons", "Cards, hours rows, luck, kept loot, runs, charts, feats, sort headings", "Blackrock Spire / 27 runs \u00b7 23h 04m inside / \u2026 / 15 lines of bosses", "Place, Outing, Loot, Figure, Honor, Control",
     "The longest ones: up to 23 lines. Two hint colors. Runs list every win and feat."),
    ("Raids", "Cards, nights, bosses, loot, raiders", "Priestess of the Eclipse / 3:05 / Eventide Blade: Wolf, need 80 / Jim 64 / 9 greeded, 8 passed", "Place, Outing, Loot, Person", "Cards repeat the page. A greed-only item lists up to 18 raiders."),
    ("Map legend", "All seven marks", "A kill / An enemy player you killed. Hover it on the map to see who.", "Control", "Plain edge only. The words are good."),
]
SECTIONS = [
    ("Every section", "The tabs along the bottom of the book.", [
        ("Grey Guild, Allies and Everyone tabs", "Why it is grey and what to turn on. The battleground pages already have that text written, but a grey tab ignores the mouse, so it never shows.", "Control", 1)]),
    ("Battlegrounds", "The biggest gap. Outside the laurels on the summary and the queue times, almost nothing here answers the mouse.", [
        ("The five bases", "On the basin map, in the Bases table and in both sets of bars: your time there, share, win rate when held, taken, saved, times you fell.", "Place", 1),
        ("Match rows", "Honor, where you spent the match, where you fell, laurels earned.", "Outing", 1),
        ("The 24 medals on the laurels page, and the matches listed for each", "The laurel tooltip the summary already has. The matches get the match tooltip.", "Honor, Outing", 1),
        ("The match by match charts", "The match behind each point. The dungeon charts already do this.", "Outing", 1),
        ("Win rate conditions", "What \u201cBy day\u201d or \u201cYour first match of a sitting\u201d counts, and your rate in those so far.", "Figure", 1),
        ("Your best matches", "The whole match behind the best damage, healing or killing blows.", "Outing", 0),
        ("The record's totals", "Average a match and your best.", "Figure", 0),
        ("Week, length, hour and weekday bars", "Matches, wins and win rate in that bar.", "Figure", 0),
        ("The reputation bar", "Reputation still to go, and what a match earns you.", "Figure", 0)]),
    ("Dungeons", "Best covered of all, but some of what it says is thin.", [
        ("The figures on a dungeon's two banners", "Which run was fastest and slowest, and what \u201cFlawless\u201d means. The dungeons thread is already adding who contributed.", "Figure", 1),
        ("Companions, and Party rows", "Runs together and the last one, on the whole row. Today only the name answers, with a class.", "Person", 1),
        ("Dungeon and raid totals", "Who contributed how much. The dungeons thread has built this one.", "Figure", 1),
        ("Boss rows with no drops", "Wipes and deaths there, where they were recorded. Today they repeat the kill count.", "Figure", 0),
        ("Need and Greed bars", "Rolls, wins, average and best.", "Figure", 0),
        ("Who beat you most", "The items you lost to them.", "Person", 0)]),
    ("Raids", "Loot and bosses are covered. The rest is not.", [
        ("Item names on a raid night", "The full item tooltip on each name. Today they all open the boss's list of drops, so you can't see an item's stats there.", "Loot", 1),
        ("Raider rows", "Nights together, the last one, guild.", "Person", 1),
        ("The figures on a raid's two banners", "How fighting time differs from time inside, and which nights they came from.", "Figure", 1),
        ("Best and worst", "The night of the fastest, longest and hardest kill. Only \u201cCruellest loss\u201d answers today.", "Outing", 0)]),
    ("Campaigns", "Names and kills are covered.", [
        ("Gear you put on", "The full item tooltip. Today the row only repeats the item's name.", "Loot", 1),
        ("Dungeon and battleground rows", "The run or match tooltip. Today they repeat the row.", "Outing", 1),
        ("Marks on the campaign map", "Who fell there, and when.", "Place", 1),
        ("The Reckoning", "Kills by class, when the best streak was, coin and vendor value apart.", "Figure", 0)]),
    ("Grudges", "Only names answer.", [
        ("The whole grudge row", "Same tooltip as the name.", "Person", 1),
        ("Encounters", "Where it happened. The page shows only a time.", "Outing", 1),
        ("Blood owed and Avenged", "How the score is counted.", "Figure", 0)]),
    ("Ledger", "Rows are covered. Most bars and the map are not.", [
        ("Zones on the My Lands and Travels map", "The zone tooltip that the list beside the map has.", "Place", 1),
        ("Text cut with \u201c\u2026\u201d (Smallest prey, some guild names)", "The whole line.", "Person", 1),
        ("Class bars", "Slain, slain by, and share of all your kills.", "Figure", 0),
        ("Level, race and guild bars under Who They Were", "Which foes are in that bar.", "Figure", 0),
        ("Weekdays under The Hours", "Kills that day, share, and its busiest hour.", "Figure", 0)]),
]


RULES = [
    ("One order", "Emblem and name, what it is, a gold line, figures, a gold line, the detail, then the click hint. Always in that order."),
    ("One look", "The dark box, gold edge and gold line you picked on December 18, on every tooltip in the book. No plain edges."),
    ("Colors mean one thing", "Gold is the main figure. Red is your deaths, or why something is grey. Green is a click. Names and items keep their class and quality colors."),
    ("Adds, never repeats", "A tooltip shows something the page doesn't. If it can't, there is no tooltip."),
    ("Twelve lines at most", "Not counting the game's item text. Lists show the top three or four, then \u201cand 6 more\u201d."),
    ("Bars for shares", "Anything that is part of a whole gets a small bar, in a column you can compare down."),
    ("One way to write things", "Dec 20, 5:04 PM. Once, twice, 3 times. 23h 04m. The hint always starts \u201cClick to\u201d."),
    ("One place", "To the right of what you point at. Tabs along the bottom open theirs above."),
]


def table(head, rows, cls=""):
    return f'<div class="scroll"><table class="{cls}"><thead><tr>' + "".join(f"<th>{h}</th>" for h in head) + "</tr></thead><tbody>" + "".join(
        "<tr>" + "".join(f"<td>{c}</td>" for c in r) + "</tr>" for r in rows) + "</tbody></table></div>"


def appendix():
    out = []
    for page, tips in json.load(open(OUT / "shapes.json", encoding="utf-8")).items():
        tips = [t for t in tips if "<Test Guild>" not in t["lines"]]
        if not tips:
            continue
        body = ""
        for t in tips:
            L = ["(the game's own item text)" if "own item tooltip" in x else x for x in t["lines"]]
            body += '<li class="%s"><b>%s</b>%s</li>' % ("" if t["gold"] else "plain", esc(L[0]), "".join("<br>" + esc(x) for x in L[1:]))
        name = page.replace("Ledger ", "Ledger, page ").replace("bg ABT", "BGs, tally").replace("bg ABL", "BGs, laurels").replace("bg AB", "BGs, Arathi Basin").replace("campaign -", "campaigns, earlier page ")
        out.append(f"<details><summary>{esc(name[0].upper() + name[1:])} <span>{len(tips)}</span></summary><ul class=\"words\">{body}</ul></details>")
    return "".join(out)


CSS = """
/* layout idea: a dark field like the game world at night, so the tooltips sit on it as they do in play; one column, pictures side by side */
:root{--bg:#1b211d;--panel:#252d27;--line:#3c473d;--ink:#e9e6d8;--soft:#aab3a4;--gold:#e6bd4e;--red:#f09a80;--display:"Alegreya SC",Georgia,serif;--body:"Alegreya Sans",Candara,"Segoe UI",sans-serif;color-scheme:dark}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--ink);font:17px/1.5 var(--body)}
main{max-width:1120px;margin:0 auto;padding:36px 20px 72px}
h1,h2,h3{font-family:var(--display);line-height:1.15;text-wrap:balance;margin:0;font-weight:700}
h1{font-size:38px}h2{font-size:28px;color:var(--gold);margin:56px 0 12px;padding-top:20px;border-top:1px solid var(--line)}h3{font-size:24px}
p{max-width:68ch;margin:10px 0}img{max-width:100%;height:auto;display:block}
.lead{font-size:20px}.note{color:var(--soft)}
.facts{display:grid;grid-template-columns:repeat(auto-fit,minmax(230px,1fr));gap:14px 28px;padding:0;margin:20px 0;list-style:none}
.facts li{border-left:3px solid var(--gold);padding-left:12px}.facts b{display:block;font-size:19px}
.type{padding:26px 0;border-bottom:1px solid var(--line)}.type:last-child{border:0}
dl{display:grid;grid-template-columns:auto 1fr;gap:4px 14px;margin:10px 0;max-width:80ch}dt{color:var(--soft)}dd{margin:0}
.pair{display:grid;grid-template-columns:minmax(0,2fr) minmax(0,3fr);gap:24px;margin-top:16px}figure{margin:0}
figcaption{color:var(--soft);margin-bottom:8px;font-weight:700}figcaption.new{color:var(--gold)}
.tips{display:flex;flex-wrap:wrap;gap:14px;align-items:flex-start}
.rules{display:grid;grid-template-columns:repeat(auto-fit,minmax(300px,1fr));gap:16px 32px}.rules b{color:var(--gold);font-size:18px}.rules p{margin:2px 0}
.scroll{overflow-x:auto;margin-top:14px}table{border-collapse:collapse;width:100%;min-width:640px;font-size:16px}
th{text-align:left;color:var(--soft);font-weight:700;border-bottom:1px solid var(--line);padding:6px 14px 6px 0}td{vertical-align:top;border-bottom:1px solid var(--line);padding:9px 14px 9px 0}
td:first-child{font-weight:700;min-width:130px}.must{color:var(--gold);font-weight:700}.nice{color:var(--soft)}
details{border-bottom:1px solid var(--line)}summary{cursor:pointer;padding:9px 0;font-weight:700}summary span{color:var(--soft);font-weight:400;margin-left:6px}summary:focus-visible{outline:2px solid var(--gold)}
.words{list-style:none;margin:0 0 16px;padding:0;columns:3 270px;column-gap:16px}.words li{break-inside:avoid;background:var(--panel);border:1px solid #8a7430;border-radius:3px;padding:7px 10px;margin:0 0 10px;font-size:14px;line-height:1.35;overflow-wrap:anywhere}.words li.plain{border-color:#8b9088}
@media(max-width:760px){.pair{grid-template-columns:1fr}h1{font-size:31px}dl{grid-template-columns:1fr}dd{margin-bottom:6px}}
"""
parts = [f"""<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><title>Chronicle tooltips</title>
<meta name="claude:search" content="An evaluation of every tooltip in the Warpath addon's Chronicle book, with a proposed standard of seven tooltip types. Shows today's tooltips beside the proposed ones, tables of what exists, what is missing and what to add, and the full wording of today's tooltips by page.">
<meta name="viewport" content="width=device-width,initial-scale=1">
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Alegreya+SC:wght@700&family=Alegreya+Sans:wght@400;700&display=swap">
<style>{CSS}</style></head><body><main>
<h1>Chronicle tooltips</h1>
<p class="lead">The Chronicle has plenty of tooltips, but they don't follow one pattern. I suggest seven types, all built on the gold-edged look you picked on December 18. Here is Blackrock Spire in the new form, on your dungeon record.</p>
{img("ctx-place", "The dungeon record with the proposed Blackrock Spire tooltip open", .5)}
<p class="note">Your real figures and the addon's own art, drawn outside the game with the game's font and border. Nothing here is in your game yet.</p>
<h2>What is wrong today</h2>
<p>I pointed at everything on about 45 pages with Lethality's and Derelect's records and wrote down each tooltip: 1,167 different ones.</p>
<ul class="facts">
<li><b>One person, three tooltips</b>The Ledger, the Grudges page and the dungeon pages each say something different about a name.</li>
<li><b>Too long</b>57 run past 12 lines. The longest is 23, mostly greed rolls or boss counts.</li>
<li><b>Mixed looks</b>152 still have the game's plain edge, and click hints come in three colors.</li>
<li><b>Some repeat the page</b>Zone rows and raid cards mostly say again what you are already reading.</li>
<li><b>Some read wrong</b>A creature that killed one character says \u201cKilled all six characters once\u201d.</li>
<li><b>Some never show</b>Grey tabs have an explanation written that can't appear.</li>
</ul>
<h2>The seven types</h2>"""]
for _, name, used, shows, pics in TYPES:
    parts.append(f'<section class="type"><h3>{name}</h3><dl><dt>Used on</dt><dd>{used}</dd><dt>Shows</dt><dd>{shows}</dd></dl>{pics}</section>')
parts.append("<h2>Rules for all of them</h2><div class=\"rules\">" + "".join(f"<div><b>{a}</b><p>{b}</p></div>" for a, b in RULES) + "</div>")
parts.append("<h2>Where we have them</h2><p>One example from each page. A slash marks a new line.</p>" + table(("Page", "On", "Says today", "Becomes", "What changes"), HAVE))
total = [r for _, _, rows in SECTIONS for r in rows]
parts.append(f"<h2>What is missing, by section</h2><p>I went through each section again for everything it shows that has no tooltip, or one that says nothing new. That gives {len(total)} places: {sum(r[3] for r in total)} should have one, and {sum(1 - r[3] for r in total)} would be nice to add.</p>")
for name, line, rows in SECTIONS:
    parts.append(f'<section class="type"><h3>{name}</h3><p class="note">{line}</p>')
    if name == "Battlegrounds":
        parts.append(f'<div class="tips">{img("bg-1", "The Farm, proposed")}{img("bg-2", "A match, proposed")}</div>')
    parts.append(table(("On", "Would say", "Type", ""), [(a, b, c, '<span class="must">Should</span>' if m else '<span class="nice">Could</span>') for a, b, c, m in rows]) + "</section>")
parts.append("<p class=\"note\">Best left without one: page headings, view buttons and tabs that already say what they do, battlegrounds that are still \u201ccoming in a later update\u201d, the Ledger's contents cards, and Settings, where the text is on the page.</p>")
parts.append("<h2>Today's wording, page by page</h2><p>One example of each different kind of tooltip, from Lethality's book. Grey borders mark the plain-edged ones. Your own name's tooltip (level, class, guild and \u201cYou\u201d) is on every page and left out.</p>" + appendix())
parts.append("</main></body></html>")
(OUT / "index.html").write_text("\n".join(parts), encoding="utf-8")
