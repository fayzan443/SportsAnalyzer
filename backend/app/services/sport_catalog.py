"""Canonical sports/skills for EkkoU mobile and pro library."""

MOBILE_SPORTS: list[tuple[str, str, list[str]]] = [
    ("Cricket", "cricket", ["Batting", "Bowling", "Fielding"]),
    ("Basketball", "basketball", ["Shooting", "Dribbling", "Defense"]),
    ("Tennis", "tennis", ["Serve", "Forehand", "Backhand"]),
    ("Golf", "golf", ["Drive", "Putting", "Iron Play"]),
    ("Football", "football", ["Shooting", "Dribbling", "Passing"]),
]

LIBRARY_SPORT_SLUGS = [slug for _, slug, _ in MOBILE_SPORTS]

PLACEHOLDER_SKILLS = {"Skill A", "Skill B", "Skill C"}
