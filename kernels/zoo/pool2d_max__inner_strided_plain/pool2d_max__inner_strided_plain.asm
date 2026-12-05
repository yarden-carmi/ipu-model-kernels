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
    INC LR12 {{ in0_d3 }} ;;
    {{ reduce('LR0', left, true) }} ; LD.MULT.CYCLIC LR12 {{ cr.shifted }} LR10 ;;
    {{ reduce('LR10', right) }} ; B pixel_done ;;
{% else %}
    LD.MULT.CYCLIC LR9 {{ cr.shifted }} LR0 ;;
    {{ reduce('LR0', left, true) }} ; B pixel_done ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR10 {{ cr.block }} ;;
    INC LR8 {{ ((h if h < k - padding else k - padding) - 1) * segments }} ;;
row:
    SET LR2 LR7 ; SET LR3 CR0 ;;
    SET LR11 LR7 ; SET LR12 CR0 ;;
    INC LR11 {{ segments - 1 }} ;;
    INC LR12 {{ in0_d3 - 2 }} ;;
    {# Reduce vertically in the original physical segments before shifting. #}
stage_segment:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR15 LR8 LR2 ;;
    SUB LR15 LR15 LR7 ; SET LR9 LR2 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; INC LR9 {{ segments }} ;;
    BLT.S LR15 LR9 stage_reduced ;;
stage_vertical:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR9 {{ segments }} ; BLT.S LR9 LR15 stage_vertical ;;
stage_reduced:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.shifted }} LR3 ; SET LR4 CR0 ; SET LR9 CR1 ;;
stage_shift:
    LD.MULT.CYCLIC LR3 {{ cr.shifted }} LR0 ;;
    MULT.RC.VE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.shifted }} LR3 ; INC LR3 1 ; INC LR4 1 ; BLT.S LR4 LR12 stage_shift ;;
    INC LR3 1 ; INC LR2 1 ; BLT.S LR2 LR11 stage_segment ;;
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ;;
pixel:
    ADD LR9 LR3 LR4 ; SET LR12 LR2 ;;
{% if padding %}
    DEC LR12 {{ padding }} ;;
    BLT.S LR12 CR0 left_edge ;;
{% endif %}
{% if k > 1 %}
    SET LR12 LR2 ;;
    INC LR12 {{ k - padding }} ;;
    DEC LR12 {{ w }} ;;
    BLT.S CR0 LR12 right_edge ;;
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
{% if padding %}
left_edge:
    INC LR12 {{ k }} ;;
    B clipped ;;
{% endif %}
right_edge:
    SUB LR12 LR0 LR12 ;;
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
    SET LR12 LR2 ;;
    DEC LR12 {{ padding }} ;;
    BGE.S CR0 LR12 pixel ;;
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
