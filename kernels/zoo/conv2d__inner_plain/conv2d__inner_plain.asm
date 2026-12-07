{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.window ~ '.L' %}
{% macro taps(next) %}
    MULT.RC.VE LR1 LR11 0 LR2 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR11 1 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR11 1 {% if w == 8 %}; INC LR14 1 ; LD.MULT R1 LR14 {{ cr.weights }}{% endif %} ;;
    {% if w == 8 %}MULT.RC.VV LR2 R1 0 LR0{% else %}MULT.RC.VE LR2 LR11 0 LR1{% endif %} {{ ds }} {{ qi }} ; ACC.ADD ; INC LR11 1 {% if next %}; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; ADD LR10 LR10 {{ cr.h }} ; BLT.S LR11 LR12 {{ next }}{% endif %} ;;
{% endmacro %}
{% macro panel(n, tag) %}
    LD.MULT R0 LR5 {{ cr.weights }} ; SET LR11 CR0 {% if w == 8 %}; SET LR14 LR5{% endif %} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; INC LR5 1 ; DEC LR11 1 ;;
    {% if n > 1 %}
    SET LR12 CR0 ;;
    INC LR12 {{ 3*(n-2)+1 }} ;;
{{ tag }}:
    {{ taps(tag) }}
    {% endif %}
    {{ taps(false) }}
    {% if w == 8 %}INC LR5 {{ n }} ;;{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; INC LR2 1 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
output_channel:
    SET LR6 CR0 ; SET LR13 LR5 ;;
output_row:
    SET LR5 LR13 ; SET LR7 LR6 ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; DEC LR7 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; SET LR8 CR0 ; INC LR5 1 ;;
ky:
    BLT.S LR7 CR0 skip ;;
    BGE.S LR7 {{ cr.h }} skip ;;
    SET LR10 LR7 ; SET LR9 CR0 ;;
    {% if panels %}
full_panel:
    {{ panel(32, 'full_mac') }}
    ADD LR10 LR10 {{ cr.h }} ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.panels }} full_panel ;;
    {% endif %}
    {% if cin % 32 %}{{ panel(cin % 32, 'tail_mac') }}{% endif %}
    B next_ky ;;
skip:
    ADD LR5 LR5 {{ cr.tap_rows }} ;;
next_ky:
    INC LR7 1 ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.three }} ky ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR6 1 ;;
    INC LR3 1 ; BLT.S LR6 {{ cr.h }} output_row ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.cout }} output_channel ;;
    HALT ;;
