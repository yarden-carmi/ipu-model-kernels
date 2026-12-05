{% set segments = w // in0_d3 %}
{% macro reduce(index, count, first=false) %}
{% if count == k %}{% set ds = cr.ds9 ~ '.L' %}
{% else %}{% set ds = cr['ds' ~ (2 * ((count - 1) // 2) + 1) ~ (2 * ((count - 1) // 2) + 2)] ~ ('.L' if count % 2 else '.H') %}{% endif %}
    MULT.RC.VE {{ index }} CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR5 {{ ds }}
{% endmacro %}
{% macro horizontal(name, left, right=0) %}
{{ name }}:
{% if right %}
    LD.MULT.CYCLIC LR9 {{ cr.shifted }} LR0 ; SET LR12 LR3 ;;
    {{ reduce('LR0', left, true) }} ; INC LR12 {{ in0_d3 }} ; LD.MULT.CYCLIC LR12 {{ cr.shifted }} LR0 ;;
    {{ reduce('LR0', right) }} ; B pixel_done ;;
{% else %}
    LD.MULT.CYCLIC LR9 {{ cr.shifted }} LR0 ;;
    {{ reduce('LR0', left, true) }} ; B pixel_done ;;
{% endif %}
{% endmacro %}
{% macro seam_pair(left) %}
    {{ reduce('LR0', left, true) }} ; INC LR5 1 ; INC LR9 1 {% if left > 1 %}; LD.MULT.CYCLIC LR9 {{ cr.shifted }} LR0 {% endif %};;
    {{ reduce('LR12', k-left) }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR10 {{ cr.block }} ;;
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
stage_shift:
    LD.MULT.CYCLIC LR3 {{ cr.shifted }} LR0 ; SET LR9 CR0 ;;
{% for shift in range(1,4) %}
    MULT.RC.VE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.shifted }} LR3 ; INC LR3 1 ; INC LR9 1 {% if shift == 3 %}; INC LR4 3 ; BLT.S LR4 LR12 stage_shift {% endif %};;
{% endfor %}
    INC LR3 1 ; INC LR2 1 ; BLT.S LR2 LR11 stage_segment ;;
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR10 CR0 ; SET LR15 CR0 ;;
    INC LR10 {{ w - k + padding }} ;;
{% if padding %}
    INC LR15 {{ padding }} ;;
{% endif %}
pixel:
    ADD LR9 LR3 LR4 ;;
{% if padding %}
    BLT.S LR2 LR15 left_edge ;;
{% endif %}
{% if k > 1 %}
    BLT.S LR10 LR2 right_edge ;;
{% endif %}
    SET LR12 CR0 ;;
    INC LR12 {{ in0_d3 - k + 1 }} ;;
    BGE.S LR4 LR12 seam ;;
    {# A run of whole windows ends at the physical seam or output-store
       boundary, whichever comes first. A whole window in the last segment
       also cannot run past the logical output width. #}
    SUB LR11 LR4 LR5 ; SET LR12 CR0 ;;
    INC LR11 127 ; INC LR12 {{ in0_d3 - k }} ;;
    BLT.S LR11 LR12 whole_run ;;
    SET LR11 LR12 ;;
whole_run:
    LD.MULT.CYCLIC LR9 {{ cr.shifted }} LR0 ; DEC LR5 1 ;;
    BGE.S LR4 LR11 whole_last ;;
    DEC LR11 1 ;;
whole_loop:
    {# LOAD sees the incremented LR9; the branch sees the old LR4. #}
    {{ reduce('LR0', k, true) }} ; LD.MULT.CYCLIC LR9 {{ cr.shifted }} LR0 ; INC LR9 1 ; INC LR4 1 ; INC LR5 1 ; BLT.S LR4 LR11 whole_loop ;;
whole_last:
    {{ reduce('LR0', k, true) }} ; SET LR2 LR9 ; INC LR5 1 ;;
{% if padding %}
    INC LR2 {{ padding }} ;;
{% endif %}
    B pixel_done ;;
seam:
{% if (128 - padding) % in0_d3 >= in0_d3 - k + 2 %}
    {# Fallback when an output store can interrupt a seam. #}
{% for n in range(k-1, 0, -1) %}
{% if n > 1 %}
    BEQ LR4 LR12 seam_{{ n }} ;;
    INC LR12 1 ;;
{% else %}
    B seam_1 ;;
{% endif %}
{% endfor %}
{% for n in range(1, k) %}
{{ horizontal('seam_' ~ n, n, k-n) }}
{% endfor %}
{% else %}
    {# A seam is entered at its first window. All windows share the
       unshifted suffix source in the next physical segment. #}
    SET LR12 {{ cr.block }} ; INC LR3 {{ in0_d3 }} ; LD.MULT.CYCLIC LR9 {{ cr.shifted }} LR0 ;;
    LD.MULT.CYCLIC LR3 {{ cr.shifted }} LR12 ; DEC LR5 1 ;;
{% for n in range(k-1, 0, -1) %}
    {{ seam_pair(n) }}
{% endfor %}
    SET LR4 CR0 ; INC LR5 1 ; INC LR2 {{ k - 1 }} ;;
    BEQ LR5 {{ cr.block }} store_seam ;;
    B pixel ;;
store_seam:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ; SET LR5 CR0 ; B pixel ;;
{% endif %}
{% if padding %}
left_edge:
    SUB LR12 LR2 LR15 ;;
    INC LR12 {{ k }} ;;
    B clipped ;;
{% endif %}
right_edge:
    SUB LR12 LR10 LR2 ;;
    INC LR12 {{ k }} ;;
clipped:
    SET LR11 CR0 ;;
{% for n in range(1, k-1) %}
    INC LR11 1 ;;
    BEQ LR12 LR11 clipped_{{ n }} ;;
{% endfor %}
    B clipped_{{ k-1 }} ;;
{% for n in range(1, k) %}
{{ horizontal('clipped_' ~ n, n) }}
{% endfor %}
pixel_done:
    INC LR2 1 ; INC LR5 1 ;;
    BEQ LR5 {{ cr.block }} store_full ;;
    BEQ LR2 LR14 store_last ;;
next_pixel:
{% if padding %}
    BGE.S LR15 LR2 pixel ;;
{% endif %}
    INC LR4 1 ;;
    SET LR12 LR4 ;;
    DEC LR12 {{ in0_d3 }} ;;
    BLT.S LR12 CR0 pixel ;;
    SET LR4 CR0 ; INC LR3 {{ in0_d3 }} ; B pixel ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ; SET LR5 CR0 ;;
    BEQ LR2 LR14 next_row ;;
    B next_pixel ;;
store_last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ;;
next_row:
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
