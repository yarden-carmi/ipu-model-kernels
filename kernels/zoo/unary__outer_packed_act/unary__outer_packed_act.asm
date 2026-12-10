{% set chunks = (in0_d1 + 127) // 128 %}
{% macro group(n) %}
    SET LR4 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% for j in range(n) %}
{% for c in range(chunks) %}
    MULT.RC.VE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.half }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {{ '; ADD LR4 LR4 ' ~ cr.shift if not loop.last else '' }} ;;
{% endfor %}
{% if not loop.last %}    ADD LR4 LR4 {{ cr.shift }} ;;{% endif %}
{% endfor %}
{% if chunks == 1 %}    INC LR1 1 ;;{% endif %}
{% endmacro %}
    DEC LR2 1 ;;
plane:
{% if in0_d3 // pack > 0 %}
    SET LR3 CR0 ;;
group_loop:
    {{ group(pack) }}
    INC LR3 1 ; BLT.S LR3 {{ cr.widthend }} group_loop ;;
{% endif %}
{% if in0_d3 % pack %}
    {{ group(in0_d3 % pack) }}
{% endif %}
    INC LR15 1 ; BLT.S LR15 {{ cr.heightend }} plane ;;
    HALT ;;
