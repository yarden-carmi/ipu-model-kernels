{% set pack = 128 // in0_d3 %}
{% set groups = (in0_d2 + pack - 1) // pack %}
{% set lastseg = in0_d2 - (groups - 1) * pack %}
{% macro group(segcount) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT.CYCLIC LR3 {{ cr.operand }} LR6 ;;
{% for s in range(segcount) %}
    MULT.RC.VE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR12 LR2 {% if s == 0 %}; INC LR1 1 ; INC LR3 1 {% endif %} ;;
    MULT.RC.VE LR5 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; INC LR2 1 ;;
{% if s + 1 < segcount %}
    INC LR4 {{ in0_d3 }} ; INC LR5 {{ in0_d3 }} ;;
{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    INC LR6 128 ; SET LR5 LR6 ; SET LR7 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ;;
d1_loop:
    SET LR1 LR10 ; SET LR11 LR10 ;;
d0_loop:
    SET LR1 LR11 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 LR6 ; SET LR9 CR0 ;;
{% if groups > 1 %}
g_loop:
    {{ group(pack) }}
    INC LR9 1 ; SET LR4 CR0 ; SET LR5 LR6 ; BLT.S LR9 {{ cr.gm1 }} g_loop ;;
{% endif %}
    {{ group(lastseg) }}
    ADD LR11 LR11 {{ cr.step0 }} ; INC LR8 1 ; BLT.S LR8 {{ cr.d0_lim }} d0_loop ;;
    ADD LR10 LR10 {{ cr.step1 }} ; SET LR11 LR10 ; SET LR8 CR0 ;;
    INC LR7 1 ; BLT.S LR7 {{ cr.d1_lim }} d1_loop ;;
    HALT ;;
