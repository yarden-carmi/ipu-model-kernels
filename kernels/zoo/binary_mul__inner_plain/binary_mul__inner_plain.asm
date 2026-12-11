{% set group_rows = (in1_d3 * 4 + 127) // 128 %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% macro group(n) %}
{% for slot in range(n) %}
{% for chunk in range(chunks) %}
{% set pos = slot * in1_d3 + chunk * 128 %}
{% set count = [128, in0_d3 - chunk * 128] | min %}
    SET LR5 LR2 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR7 CR0 ;;
    INC LR5 {{ pos // 128 }} ; INC LR7 {{ pos % 128 }} ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
{% if pos % 128 + count > 128 %}
    INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR6 ;;
{% endif %}
    MULT.RC.VV LR7 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if count < 128 else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endfor %}
{% endfor %}
    INC LR2 {{ group_rows }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR1 ; SET LR6 CR0 ;;
    INC LR6 128 ; DEC LR1 1 ;;
plane:
{% if in0_d2 // 4 > 0 %}
    SET LR4 CR1 ;;
group_loop:
    {{ group(4) }}
    INC LR4 1 ; BLT.S LR4 {{ cr.groups }} group_loop ;;
{% endif %}
{% if in0_d2 % 4 %}
    {{ group(in0_d2 % 4) }}
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.planes }} plane ;;
    HALT ;;
