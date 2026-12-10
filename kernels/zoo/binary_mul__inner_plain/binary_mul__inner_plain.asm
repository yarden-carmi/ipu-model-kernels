{% set qfi = cr.qf_in0 ~ '.L' %}
{% set qfo = cr.qf_out0 ~ '.L' %}
{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% macro loadlut(table) %}
    LD.LUT 0 {{ table }} LR0 ;;
    INC LR0 1 ;; LD.LUT 1 {{ table }} LR0 ;;
    INC LR0 1 ;; LD.LUT 2 {{ table }} LR0 ;;
    INC LR0 1 ;; LD.LUT 3 {{ table }} LR0 ;;
    INC LR0 1 ;; LD.LUT 4 {{ table }} LR0 ;;
    SET LR0 CR0 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
    INC LR1 128 ;;
    {{ loadlut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qfi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qfi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    {% for i in range(8) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qfi }} ; ACC.{{ 'ADD.FIRST' if i == 0 else 'ADD' }} ;;
    {% endfor %}
    {{ loadlut(cr.lut_reciprocal) }}
    ACTIVATE.QUANTIZE reciprocal {{ full }} {{ qfi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.scalar }} ;;
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
group:
    SET LR5 CR1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR1 ; BEQ {{ cr.chunks }} CR1 last ;;
chunk:
    MULT.RC.VE LR1 LR1 0 LR0 {{ full }} {{ qfi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qfo }} {{ cr.out0 }} LR4 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR1 ; INC LR2 1 ; INC LR4 1 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.chunks }} chunk ;;
last:
    MULT.RC.VE LR1 LR1 0 LR0 {{ tail }} {{ qfi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ qfo }} {{ cr.out0 }} LR4 ; INC LR4 1 ;;
    INC LR2 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.groups }} group ;;
    HALT ;;
