{% set segments = w // in0_d3 %}
{% macro reduce(index, count, first=false) %}
{% if count == k %}{% set ds = cr.ds9 ~ '.L' %}
{% else %}{% set ds = cr['ds' ~ (2 * ((count - 1) // 2) + 1) ~ (2 * ((count - 1) // 2) + 2)] ~ ('.L' if count % 2 else '.H') %}{% endif %}
    MULT.RC.VE {{ index }} CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR5 {{ ds }}
{% endmacro %}
{% macro vertical(name, left, right=0) %}
{{ name }}:
    LD.MULT.CYCLIC LR9 {{ cr.shifted }} LR0 ; {% if right %}SET LR12 LR9 {% else %}SET LR12 LR11 {% endif %} ;;
{% if right %}
    SUB LR12 LR12 LR4 ;;
    INC LR12 {{ in0_d3 }} ;;
    {{ reduce('LR0', left, true) }} ; LD.MULT.CYCLIC LR12 {{ cr.shifted }} LR10 ; BGE.S LR9 LR11 {{ name }}_tail ;;
{% for i in range(k - 1) %}
    {{ reduce('LR10', right) }} ; LD.MULT.CYCLIC LR9 {{ cr.shifted }} LR0 ; INC LR9 {{ segments * in0_d3 }} ;;
    {{ reduce('LR0', left) }} ; LD.MULT.CYCLIC LR12 {{ cr.shifted }} LR10 ; INC LR12 {{ segments * in0_d3 }} ; BGE.S LR9 LR11 {{ name }}_tail ;;
{% endfor %}
{{ name }}_tail:
    {{ reduce('LR10', right) }} ; B pixel_done ;;
{% else %}
    DEC LR12 {{ segments * in0_d3 }} ; BGE.S LR9 LR11 {{ name }}_single ;;
    {{ reduce('LR0', left, true) }} ; LD.MULT.CYCLIC LR9 {{ cr.shifted }} LR0 ; INC LR9 {{ segments * in0_d3 }} ; BGE.S LR9 LR12 {{ name }}_tail ;;
{% for i in range(k - 2) %}
    {{ reduce('LR0', left) }} ; LD.MULT.CYCLIC LR9 {{ cr.shifted }} LR0 ; INC LR9 {{ segments * in0_d3 }} ; BGE.S LR9 LR12 {{ name }}_tail ;;
{% endfor %}
{{ name }}_tail:
    {{ reduce('LR0', left) }} ; B pixel_done ;;
{{ name }}_single:
    {{ reduce('LR0', left, true) }} ; B pixel_done ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR10 {{ cr.block }} ;;
    INC LR8 {{ ((h if h < k - padding else k - padding) - 1) * segments }} ;;
row:
    SET LR2 LR7 ; SET LR3 CR0 ; SET LR9 CR1 ;;
    SET LR11 LR8 ; SET LR12 CR0 ;;
    INC LR11 {{ segments - 1 }} ;;
    INC LR12 {{ in0_d3 - 1 }} ;;
stage_row:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; SET LR4 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.shifted }} LR3 ;;
stage_shift:
    LD.MULT.CYCLIC LR3 {{ cr.shifted }} LR0 ;;
    INC LR3 1 ; INC LR4 1 ;;
    MULT.RC.VE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.shifted }} LR3 ; BLT.S LR4 LR12 stage_shift ;;
    INC LR3 1 ; INC LR2 1 ; BLT.S LR2 LR11 stage_row ;;
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ;;
pixel:
    SET LR9 LR3 ; SUB LR11 LR8 LR7 ; SET LR12 LR2 ;;
    ADD LR11 LR11 LR3 ;;
    ADD LR9 LR9 LR9 ;;
    ADD LR15 LR9 LR9 ;;
    ADD LR9 LR15 LR15 ;;
    ADD LR9 LR9 LR9 ;;
    ADD LR9 LR9 LR9 ;;
    SUB LR9 LR9 LR15 ;;
    ADD LR11 LR11 LR11 ;;
    ADD LR15 LR11 LR11 ;;
    ADD LR11 LR15 LR15 ;;
    ADD LR11 LR11 LR11 ;;
    ADD LR11 LR11 LR11 ;;
    SUB LR11 LR11 LR15 ;;
    ADD LR9 LR9 LR4 ; ADD LR11 LR11 LR4 ;;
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
{{ vertical('whole', k) }}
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
{{ vertical('seam_' ~ n, n, k-n) }}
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
    SET LR15 CR0 ;;
{% for n in range(1, k-1) %}
    INC LR15 1 ;;
    BEQ LR12 LR15 clipped_{{ n }} ;;
{% endfor %}
    B clipped_{{ k-1 }} ;;
{% for n in range(1, k) %}
{{ vertical('clipped_' ~ n, n) }}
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
    SET LR4 CR0 ; INC LR3 1 ; B pixel ;;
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
