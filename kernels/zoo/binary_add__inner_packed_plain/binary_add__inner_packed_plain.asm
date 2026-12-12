{# Gather spatial values from each channel-packed input row into the output row. #}
{% macro four(prefetch) %}
{% for slot in range(128 // out0_d1) %}
    MULT.EE LR7 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR8 {{ cr.one }}.L ; {% if loop.first %}SET LR7 LR12{% else %}INC LR7 {{ out0_d1 }}{% endif %} ; INC LR8 1 {% if prefetch and loop.last %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in1 }} ; BLT.S LR8 {{ cr.limit }} gather{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR12 CR0 ; DEC LR6 1 ;;
channel:
    SET LR5 CR0 ; SET LR11 {{ cr.pairs }} ;;
pair:
    SET LR10 {{ cr.valid_rows }} ;;
row:
    LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR8 {{ cr.minus_one }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
gather:
    {{ four(true) }}
    {{ four(false) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ; DEC LR10 1 ; BLT.S CR0 LR10 row ;;
{% if ((2 * out0_d3 + 255) // 256) * 2 > (2 * out0_d3 // 128) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; DEC LR11 1 ; BLT.S CR0 LR11 pair ;;
{% else %}
    DEC LR11 1 ; BLT.S CR0 LR11 pair ;;
{% endif %}
    INC LR12 1 ; BLT.S LR12 {{ cr.channels }} channel ;;
    HALT ;;
