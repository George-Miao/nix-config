pkgs:
pkgs.writeShellApplication {
  name = "codex-usage";
  runtimeInputs = with pkgs; [
    coreutils
    jq
  ];
  text = ''
    emit_error() {
      jq -cn \
        --arg text "Codex ?" \
        --arg tooltip "Codex usage is unavailable" \
        '{ text: $text, tooltip: $tooltip }'
    }

    if ! usage="$(omp usage --json --redact --provider openai-codex 2>/dev/null)"; then
      emit_error
      exit 0
    fi

    if ! row="$(
      jq -r '
        (.reports // [] | map(select(.provider == "openai-codex")) | first) as $report
        | (
            ($report.limits // [])
            | map(
                select(
                  .scope.windowId == "7d"
                  and (.scope.tier == null)
                )
              )
            | first
          ) as $weekly
        | if
            $report == null
            or $weekly == null
            or $weekly.amount.used == null
            or $weekly.window.resetsAt == null
          then
            empty
          else
            [
              ($weekly.amount.used | floor),
              $weekly.window.resetsAt,
              ($report.resetCredits.availableCount // 0)
            ]
            | @tsv
          end
      ' <<< "$usage" 2>/dev/null
    )"; then
      emit_error
      exit 0
    fi

    if [[ -z "$row" ]]; then
      emit_error
      exit 0
    fi

    IFS=$'\t' read -r used resets_at banked <<< "$row"
    seconds_left=$((resets_at / 1000 - $(date +%s)))
    if ((seconds_left < 0)); then
      seconds_left=0
    fi
    days=$((seconds_left / 86400))
    hours=$(((seconds_left % 86400) / 3600))

    case "$banked" in
      0) resets_text="No Reset" ;;
      1) resets_text="1 Reset" ;;
      *) resets_text="$banked Resets" ;;
    esac

    text="$used% ''${days}d''${hours}h | $resets_text"
    tooltip="Codex weekly limit: $used% used"$'\n'"Resets in ''${days}d''${hours}h"$'\n'"Banked resets: $resets_text"

    jq -cn \
      --arg text "$text" \
      --arg tooltip "$tooltip" \
      '{ text: $text, tooltip: $tooltip }'
  '';
}
