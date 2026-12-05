{% set segments = w // in0_d3 %}
{% macro reduce(index, count, first=false) %}
{% if count == k %}{% set ds = cr.ds9 ~ '.L' %}
{% else %}{% set ds = cr['ds' ~ (2 * ((count - 1) // 2) + 1) ~ (2 * ((count - 1) // 2) + 2)] ~ ('.L' if count % 2 else '.H') %}{% endif %}
    MULT.RC.VE {{ index }} CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR5 {{ ds }}
{% endmacro %}
{# Each start segment owns its whole windows and the seams to its right.
   The next segment's unshifted row stays in cyclic slot 1 across the seam.
   Prefetch the next shifted row into slot 0 while reducing the current one. #}
{% macro horizontal_segment(seg) %}
{% set base = seg * in0_d3 %}
{% set edge = base + in0_d3 %}
{% set first = 0 if seg == 0 else base + padding %}
{% set stop = out0_d2 if out0_d2 < edge + padding else edge + padding %}
{% if first < stop %}
    SET LR9 LR3 ;;
    LD.MULT.CYCLIC LR9 {{ cr.shifted }} LR0 {% if seg + 1 < segments %}; INC LR3 {{ in0_d3 }} {% endif %};;
{% if seg + 1 < segments %}
    LD.MULT.CYCLIC LR3 {{ cr.shifted }} LR12 ;;
{% endif %}
{% for x in range(first, stop) %}
{% set start = x - padding if x >= padding else 0 %}
{% set end = x - padding + k if x - padding + k < w else w %}
{% set left = (end if end < edge else edge) - start %}
    {{ reduce('LR0', left, true) }} ; INC LR5 1 {% if x + 1 < stop and x >= padding %}; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.shifted }} LR0 {% endif %};;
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
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ;;
    INC LR8 {{ ((h if h < k - padding else k - padding) - 1) * segments }} ;;
row:
    SET LR2 LR7 ; SET LR3 CR0 ;;
    SET LR11 LR7 ; SET LR12 CR0 ;;
    INC LR11 {{ segments - 1 }} ;;
    INC LR12 {{ in0_d3 - 4 }} ;;
    {# Reduce vertically in the original physical segments before shifting. #}
stage_segment:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR15 LR8 LR2 ;;
    SUB LR15 LR15 LR7 ; SET LR9 LR2 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; INC LR9 {{ segments }} ;;
    BLT.S LR15 LR9 stage_reduced ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    BGE.S LR9 LR15 stage_vertical_last ;;
    DEC LR15 {{ segments }} ;;
stage_vertical_next:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; INC LR9 {{ segments }} ; BLT.S LR9 LR15 stage_vertical_next ;;
stage_vertical_last:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
stage_reduced:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.shifted }} LR3 ; SET LR4 CR0 ;;
    {# One load supplies three legal cyclic shifts. Only the valid suffix
       of each shifted row is consumed by the horizontal reduction. #}
stage_shift:
    LD.MULT.CYCLIC LR3 {{ cr.shifted }} LR0 ; SET LR9 CR0 ;;
{% for shift in range(1,4) %}
    MULT.RC.VE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.shifted }} LR3 ; INC LR3 1 ; INC LR9 1 {% if shift == 3 %}; INC LR4 3 ; BLT.S LR4 LR12 stage_shift {% endif %};;
{% endfor %}
    INC LR3 1 ; INC LR2 1 ; BLT.S LR2 LR11 stage_segment ;;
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
