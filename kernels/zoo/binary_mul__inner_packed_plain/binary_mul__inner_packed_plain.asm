{% if broadcast == 'row' and in0_d3 == 64 and in1_d3 == 64 %}
{% macro upper(first) %}
    MULT.RC.VV LR8 R0 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if not first %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR14 CR0 ;;
    DEC LR2 1 ;;
    SET LR8 CR0 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    INC LR8 64 ;;
row_loop:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; SET LR4 LR9 ; SET LR5 LR10 ;;
    SET LR6 LR11 ; SET LR7 LR12 ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% for i in range(8) %}{{ upper(loop.first) }}{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR0 1 ; INC LR2 1 ;;
    BLT.S LR0 LR15 row_loop ;;
    HALT ;;
{% else %}
{% set p = [1, 128 // in0_d3] | max %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR14 CR0 ;;
    SET LR8 CR0 ; DEC LR0 1 ; DEC LR2 1 ;;
col_row:
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ;;
col_group:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; INC LR0 1 ;;
{% for c in range(p) %}
    BGE.S LR3 {{ cr.colchannels }} col_store ;;
    LD.MULT R0 LR12 {{ cr.in1 }} ; SET LR4 LR9 ; SET LR5 LR10 ;;
    SET LR6 LR9 ; SET LR7 LR10 ;;
{% for i in range(0, in0_d3, 8) %}
{% set n = [8, in0_d3-i] | min %}
    ADDBI LRD4 {{ c * in0_d3 + i + n - 8 }} ; ADDBI LRD6 {{ c * in0_d3 + i + n - 8 }} ;;
    MULT.RC.VE LR14 LR11 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 {{ 8-n }} ;;
{% if not loop.last %}
    SET LR4 LR9 ; SET LR5 LR10 ; SET LR6 LR9 ;;
    SET LR7 LR10 ;;
{% endif %}
{% endfor %}
    INC LR3 1 ; INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 col_nowrap_{{ c }} ;;
    INC LR12 1 ;;
col_nowrap_{{ c }}:
    SET LR14 CR0 ;;
{% endfor %}
col_store:
    INC LR1 1 ;;
    BGE.S LR1 {{ cr.colgroups }} col_last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.colds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    BLT.S LR1 {{ cr.colgroups }} col_group ;;
col_last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.colds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    INC LR8 1 ;;
    BLT.S LR8 LR13 col_row ;;
    HALT ;;
{% endif %}
