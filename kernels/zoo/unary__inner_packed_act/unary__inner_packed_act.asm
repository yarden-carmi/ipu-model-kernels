{# Pack the second reciprocal into the upper half; sub-8 widths use
   the trailing entries of the reshape index pairs. #}
{% macro move(mult, offset, source_offset=0) %}
    SET LR4 LR13 ; SET LR5 LR14 ; SET LR6 LR13 ;;
    SET LR7 LR14 ;;
    ADDBI LRD6 {{ offset }}{% if source_offset %} ; ADDBI LRD4 {{ source_offset }}{% endif %} ;;
{% for i in range((in1_d3 + 7) // 8) %}
{% set end = [8*(i+1), in1_d3]|min %}
{% set step = 8 if 8*(i+1) <= in1_d3 else in1_d3 % 8 %}
    {{ mult }} ; ACC.RESHAPE LRD4 LRD6 {{ [0, 8-end]|max }}{% if i %} ; ADDBI LRD4 {{ step }} ; ADDBI LRD6 {{ step }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% set den = 'MULT.VE LR0 ' ~ cr.prescale ~ ' 0 LR0 ' ~ cr.single ~ '.L ' ~ cr.qf_in1 ~ '.L' %}
{% set rhs = 'MULT.RC.VV LR0 R0 0 LR0 ' ~ cr.single ~ '.L ' ~ cr.qf_in0 ~ '.L' %}
{% macro pair(tag, second) %}
{% if second %}
    INC LR3 1 ; LD.MULT R0 LR3 {{ cr.in1 }} ;;
    {{ den }} ; ACC.ADD.FIRST ;;
    {{ move(den, in1_d3) }}
    ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.double }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR12 ; DEC LR3 1 ;;
    LD.MULT R0 LR12 {{ cr.recip }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.single }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {{ move('MULT.VE LR0 CR1 0 LR0 ' ~ cr.single ~ '.L ' ~ cr.qf_in0 ~ '.L', in1_d3, in1_d3) }}
    ACTIVATE.QUANTIZE identity {{ cr.double }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR12 ;;
    LD.MULT R1 LR12 {{ cr.recip }} ;;
{% endif %}
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
    {{ den }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; INC LR3 {{ 2 if second else 1 }} ; SUB LR1 LR8 {{ cr.stride }} ; SET LR9 CR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
{% set ds = cr.double if second else cr.single %}
channel_{{ tag }}:
    ADD LR1 LR1 {{ cr.stride }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.prescale }} 0 LR0 {{ cr.single }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR11 ;;
    LD.MULT.CYCLIC LR11 {{ cr.recip }} LR0 ;;
    {{ rhs }} ; ACC.ADD.FIRST{% if not second %} ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR9 1 ; BLT.S LR9 {{ cr.channel_last }} channel_{{ tag }}{% endif %} ;;
{% if second %}
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.single }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR9 1 ; BLT.S LR9 {{ cr.channel_last }} channel_{{ tag }} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR8 CR0 ; SET LR12 CR1 ;;
    SET LR11 CR1 ;;
    INC LR11 1 ;;
    DEC LR2 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR2 ; INC LR2 1 ;;
{% endfor %}
    SET LR2 CR0 ;;
    SET LR3 CR0 ;;
batch:
    SET LR10 CR0 ;;
{% if in0_d2 >= 2 %}
height_pair:
    {{ pair('full', true) }}
    INC LR8 1 ; INC LR10 1 ; BLT.S LR10 {{ cr.pair_last }} height_pair ;;
{% endif %}
{% if in0_d2 % 2 %}
    {{ pair('tail', false) }}
{% endif %}
    SET LR8 LR1 ;;
    INC LR8 1 ; INC LR2 1 ; BLT.S LR2 LR15 batch ;;
    HALT ;;
