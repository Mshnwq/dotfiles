# Body of `claude-dash` (dash.nix): the running Claude sessions with their cost.
# Sessions come from `claude agents --json`, costs from the local logs (ccusage).
usage() {
  echo "usage: claude-dash [--once]   (--once: print the table and exit)" >&2
  exit 2
}
once=
case "${1:-}" in
"") ;;
--once) once=1 ;;
*) usage ;;
esac

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
echo '{"sessions":[]}' >"$tmp/costs.json"
costs_at=-999

# Reading every log takes a few CPU seconds: once a minute, not on every redraw.
# Not --offline: the price list ccusage ships is older than the newest models.
refresh_costs() {
  ((SECONDS - costs_at >= 60)) || return 0
  costs_at=$SECONDS
  if ccusage claude session --json >"$tmp/new.json" 2>/dev/null &&
    jq -e '.sessions' "$tmp/new.json" >/dev/null 2>&1; then
    mv "$tmp/new.json" "$tmp/costs.json"
  fi
}

table() {
  claude agents --json >"$tmp/agents.json" 2>/dev/null </dev/null || {
    echo "claude-dash: \`claude agents --json\` failed" >&2
    return 1
  }
  jq -rn --slurpfile agents "$tmp/agents.json" --slurpfile costs "$tmp/costs.json" '
    def pad(n): tostring | if length > n then .[:n - 1] + "…" else . + " " * (n - length) end;
    def lpad(n): tostring | " " * ([n - length, 0] | max) + .;
    def color(c): "\u001b[\(c)m\(.)\u001b[0m";
    def money: . * 100 | round | tostring | lpad(3) | gsub(" "; "0") | "$" + .[:-2] + "." + .[-2:];
    def ago: (now - .) / 60 | floor
      | if . < 1 then "now" elif . < 60 then "\(.)m" elif . < 1440 then "\(. / 60 | floor)h"
        else "\(. / 1440 | floor)d" end;
    def epoch: sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601;
    def project: split("/") | if .[-1] == "main" then .[-2:] | join("/") else .[-1] end;
    def model: sub("^claude-"; "") | sub("-(?<a>[0-9]+)-(?<b>[0-9]{1,2})$"; " \(.a).\(.b)");

    (reduce $costs[0].sessions[] as $c ({}; .[$c.sessionId] = $c)) as $cost
    | [ $agents[0][]
        | $cost[.sessionId // ""] as $c
        | (.status // .state // "?") as $s
        | {
            project: (.cwd | project), name: (.name // "-"),
            rank: (if .state == "blocked" or $s == "waiting" then 0
                   elif $s == "busy" or $s == "working" then 1 else 2 end),
            status: (if .state == "blocked" or $s == "waiting" then "needs you"
                     elif $s == "busy" then "working" else $s end),
            model: ([$c.modelBreakdowns // [] | sort_by(-.cost)[] | .modelName][0] // "-" | model),
            cost: ($c.totalCost // 0), known: ($c != null),
            last: ($c.lastActivity // null | if . then epoch | ago else "-" end)
          } ]
    | sort_by(.rank, .project, .name) as $rows
    | (("PROJECT" | pad(18)) + " " + ("SESSION" | pad(36)) + " " + ("STATUS" | pad(10)) + " "
        + ("MODEL" | pad(12)) + " " + ("COST" | lpad(9)) + "  " + ("LAST" | lpad(4))
        | color("1")),
      ($rows[] | (.project | pad(18)) + " " + (.name | pad(36)) + " "
        + (.rank as $r | .status | pad(10) | color(["31", "32", "90"][$r])) + " " + (.model | pad(12)) + " "
        + (if .known then .cost | money else "-" end | lpad(9)) + "  " + (.last | lpad(4))),
      (if $rows == [] then "No running sessions." else
        ("\($rows | length) sessions, \([$rows[] | select(.rank == 0)] | length) waiting for you"
          | pad(79)) + " " + ($rows | map(.cost) | add | money | lpad(9)) | color("1") end)
  '
}

if [[ -n $once ]]; then
  refresh_costs
  table
  exit
fi

while true; do
  out=$(table 2>&1) || true
  printf '\033[H\033[2J%s\n\n\033[90mCost: what the tokens would cost on the API. q: quit, r: refresh costs\033[0m\n' "$out"
  if ((SECONDS - costs_at >= 60)); then
    refresh_costs # after the first draw, so the popup is never blank
    continue
  fi
  key=
  read -rsn1 -t 5 key || true
  case "$key" in
  q | $'\e') exit 0 ;;
  r) costs_at=-999 ;;
  esac
done
