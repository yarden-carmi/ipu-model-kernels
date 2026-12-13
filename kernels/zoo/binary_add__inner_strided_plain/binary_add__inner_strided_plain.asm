{# Walk the output in [batch, height, channel] order. The first input's
   view linearizes height and channel before applying its stored layout. #}
{% set chunks = (out0_d3 + 127) // 128 %}
{% set total = in0_d1 * in0_d2 * chunks %}
{% set step = in0_d1 * chunks %}
{% set plane = in1_d2 * chunks %}
{% macro row() %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR6 LR3 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if chunks == 1 %}; ADD LR1 LR1 {{ cr.source_step }} ; ADD LR2 LR2 {{ cr.input_step }} ; INC LR3 1{% endif %} ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ;;
height:
    SET LR5 CR0 ; SET LR2 LR4 ;;
channel:
{% for k in range(chunks) %}
    {{ row() }}
{% if k + 1 < chunks %}
    INC LR1 1 ; INC LR2 1 ; INC LR3 1 ;;
{% endif %}
{% endfor %}
{% if chunks != 1 %}
    ADD LR1 LR1 {{ cr.source_step }} ; ADD LR2 LR2 {{ cr.input_step }} ; INC LR3 1 ;;
{% endif %}
    BLT.S LR1 {{ cr.source_total }} nowrap ;;
    SUB LR1 LR1 {{ cr.source_wrap }} ;;
nowrap:
    INC LR5 1 ; BLT.S LR5 {{ cr.channel_end }} channel ;;
    INC LR4 {{ chunks }} ; BLT.S LR4 {{ cr.height_end }} height ;;
    HALT ;;
