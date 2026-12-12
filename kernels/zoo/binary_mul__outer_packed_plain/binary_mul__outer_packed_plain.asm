{% set c = in0_d1 %}
{% set chunks = (c + 127) // 128 %}
{% set group_rows = ((2*c + 255)//256)*2 %}
{% macro pixel(p) %}
{% for k in range(chunks) %}
{% set offset = p*c + 128*k %}
{% set row = offset // 128 %}
{% set shift = offset % 128 %}
    SET LR4 LR1 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    {% if row %}INC LR4 {{ row }} ;{% endif %} {% if k %}INC LR5 {{ k }} ;{% endif %} SET LR7 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    {% if shift and row + 1 < group_rows %}INC LR4 1 ; INC LR6 128 ;; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR6 ;;{% endif %}
    LD.MULT R0 LR5 {{ cr.in1 }} {% if shift and shift % 16 in [0, 1, 2, 3, 13, 14, 15] %}; INC LR7 {{ shift }}{% endif %} ;;
    {% if shift % 16 not in [0, 1, 2, 3, 13, 14, 15] %}
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    ADDBI LRD10 {{ shift }} ; INC LR15 {{ 127-shift }} ;;
scalar_first_{{p}}_{{k}}:
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 7 ;;
    ADDBI LRD10 1 ; ADDBI LRD12 1 ; INC LR7 1 ;;
    INC LR14 1 ; BLT.S LR14 LR15 scalar_first_{{p}}_{{k}} ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ;;
    INC LR15 {{ [c - k*128, 128] | min - (128-shift) - 1 }} ;;
scalar_second_{{p}}_{{k}}:
    MULT.RC.VE LR6 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 7 ;;
    ADDBI LRD10 1 ; ADDBI LRD12 1 ; INC LR7 1 ;;
    INC LR14 1 ; BLT.S LR14 LR15 scalar_second_{{p}}_{{k}} ;;
    {% else %}
    MULT.RC.VV LR7 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if k == chunks-1 %}{{ cr.odd_tail }}{% else %}{{ cr.full }}{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR8 CR0 ; DEC LR3 1 ;;
row_loop:
{% if in0_d3 // 2 %}
    SET LR9 CR0 ;;
pair_loop:
    {{ pixel(0) }}
    {{ pixel(1) }}
    INC LR1 {{ group_rows }} ; INC LR9 1 ; BLT.S LR9 {{ cr.pairs }} pair_loop ;;
{% endif %}
{% if in0_d3 % 2 %}
    {{ pixel(0) }}
    INC LR1 {{ group_rows }} ;;
{% endif %}
    INC LR8 1 ; BLT.S LR8 {{ cr.rows }} row_loop ;;
    HALT ;;
