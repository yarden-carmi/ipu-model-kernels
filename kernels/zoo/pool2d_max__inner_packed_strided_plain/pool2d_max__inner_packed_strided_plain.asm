{% set segments = w // (in0_d3 * 4) %}
{% set five_tap_prefix = k == 9 and padding == 4 and h >= 5 %}
{# Shifted rows at 0, 3, 6, 9 cover all 28 starts using the two legal
   cyclic offset bands 0..3 and 13..19. #}
{% set anchors = 4 %}
{% macro anchor(x) %}{{ 0 if x <= 3 or (13 <= x and x <= 19) else ((x - 1) // 3 if x < 13 else (x - 17) // 3) }}{% endmacro %}
{% macro reduce(index, count, first=false) %}
{% if count == k %}{% set ds = cr.ds9 ~ '.L' %}
{% else %}{% set ds = cr['ds' ~ (2 * ((count - 1) // 2) + 1) ~ (2 * ((count - 1) // 2) + 2)] ~ ('.L' if count % 2 else '.H') %}{% endif %}
    MULT.RC.VE {{ index }} CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR5 {{ ds }}
{% endmacro %}
{# Each start segment owns its whole windows and the seams to its right.
   The next segment's unshifted row stays in cyclic slot 1 across the seam.
   Prefetch the next shifted row into slot 0 while reducing the current one. #}
{% macro horizontal_segment(seg) %}
{% set base = seg * in0_d3 * 4 %}
{% set edge = base + in0_d3 * 4 %}
{% set first = 0 if seg == 0 else base + padding %}
{% set stop = out0_d2 if out0_d2 < edge + padding else edge + padding %}
{% if first < stop %}
    SET LR9 LR3 ; SET LR4 CR0 ; LD.MULT.CYCLIC LR9 {{ cr.shifted }} LR0 ;;
{% if seg + 1 < segments %}
    INC LR3 {{ anchors }} ; LD.MULT.CYCLIC LR3 {{ cr.shifted }} LR12 ;;
{% endif %}
{% for chunk in range((stop - first + 15) // 16) %}
{% for x in range(first + chunk * 16, [stop, first + (chunk + 1) * 16] | min) %}
{% set start = x - padding if x >= padding else 0 %}
{% set end = x - padding + k if x - padding + k < w else w %}
{% set left = (end if end < edge else edge) - start %}
{% set local = start - base %}
{% set a = anchor(local % 16) | int %}
{% set offset = local - 3 * a %}
{% set prev = (local - 1) if x > first and x > padding else local %}
{% set delta = offset - (prev - 3 * (anchor(prev % 16) | int)) %}
{% set step = (anchor((local + 1) % 16) | int) - a if x + 1 < stop and x >= padding else 0 %}
    {{ reduce('LR4', left, true) }} ; INC LR5 1 {% if delta %}; {{ 'INC' if delta > 0 else 'DEC' }} LR4 {{ delta if delta > 0 else -delta }} {% endif %}{% if step %}; {{ 'INC' if step > 0 else 'DEC' }} LR9 {{ step if step > 0 else -step }} ; LD.MULT.CYCLIC LR9 {{ cr.shifted }} LR0 {% endif %};;
{% if end > edge %}
    {{ reduce('LR12', end - edge) }} ;;
{% endif %}
{% if (x + 1) % 128 == 0 or x + 1 == out0_d2 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full ~ '.L' if (x + 1) % 128 == 0 else cr.last ~ '.L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ; SET LR5 CR0 ;;
{% if x + 1 < out0_d2 %}
    DEC LR5 1 ;;
{% endif %}
{% endif %}
{% endfor %}
{% endfor %}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ;;
    INC LR10 3 ;;
    INC LR8 {{ ((h if h < k - padding else k - padding) - 1) * segments }} ;;
row:
    SET LR2 LR7 ; SET LR3 CR0 ;;
    SET LR11 LR7 ;;
    INC LR11 {{ segments - 1 }} ;;
    {# The first five taps exist even on the clipped top and bottom rows. #}
{% if five_tap_prefix %}
    {# LR15 names the penultimate source row. The cyclic load uses the
       updated LR9, while the loop condition compares its previous value. #}
    SET LR15 LR8 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; SET LR9 LR2 ;;
    DEC LR15 {{ segments }} ;;
{% endif %}
{% for segment in range(segments) %}
{% if five_tap_prefix %}
{% for tap in range(4) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX{{ '.FIRST' if tap == 0 else '' }} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; INC LR9 {{ segments }} {% if tap == 3 %}; BGE.S LR9 LR15 stage_vertical_last_{{ segment }} {% endif %};;
{% endfor %}
stage_vertical_next_{{ segment }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; INC LR9 {{ segments }} ; BLT.S LR9 LR15 stage_vertical_next_{{ segment }} ;;
stage_vertical_last_{{ segment }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.shifted }} LR3 ;;
{% else %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR15 LR8 LR2 ;;
    SUB LR15 LR15 LR7 ; SET LR9 LR2 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; INC LR9 {{ segments }} ;;
    BLT.S LR15 LR9 stage_reduced_{{ segment }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    BGE.S LR9 LR15 stage_vertical_last_{{ segment }} ;;
    DEC LR15 {{ segments }} ;;
stage_vertical_next_{{ segment }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; INC LR9 {{ segments }} ; BLT.S LR9 LR15 stage_vertical_next_{{ segment }} ;;
stage_vertical_last_{{ segment }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
stage_reduced_{{ segment }}:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.shifted }} LR3 ;;
{% endif %}
    {# Generate the three additional anchors by shifting three lanes each time. #}
{% for anchor in range(1, anchors) %}
    LD.MULT.CYCLIC LR3 {{ cr.shifted }} LR0 ;;
     MULT.RC.VE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.shifted }} LR3 ; INC LR3 1 {% if anchor == anchors - 1 and five_tap_prefix %}; INC LR2 1 ; INC LR15 1 {% endif %};;
{% endfor %}
{% if five_tap_prefix %}
    {# On loop exit this prefetch reaches the next source image row, which
       is in bounds because the current vertical window has at least five taps. #}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; SET LR9 LR2 ; INC LR3 1 ;;
{% else %}
    INC LR3 1 ; INC LR2 1 ;;
{% endif %}
{% endfor %}
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR12 {{ cr.block }} ;;
    DEC LR5 1 ;;
{% for seg in range(segments) %}
{{ horizontal_segment(seg) }}
{% endfor %}
    INC LR1 1 ;;
    SET LR12 LR1 ;;
{% if padding %}
    DEC LR12 {{ padding }} ;;
{% endif %}
    BGE.S CR0 LR12 no_start_inc ;;
    INC LR7 {{ segments }} ;;
no_start_inc:
    BGE.S LR1 {{ cr.end_limit }} no_end_inc ;;
    INC LR8 {{ segments }} ;;
no_end_inc:
    BLT.S LR1 LR13 row ;;
    HALT ;;
