{% macro add(mask, next_row) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; {{ next_row }} ;;
{% endmacro %}
{% set items = out0_d0 * out0_d2 %}
{% set pack = out0_d3 %}
{% set full = pack * pack %}
{% if full % 128 == 0 %}
    SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if out0_d1 * ((items + pack - 1) // pack) * ((full + 127) // 128) > 1 %}
row:
    {{ add('CR15.L', 'INC LR5 1 ; LD.MULT R0 LR5 ' ~ cr.in0 ~ ' ; BLT.S LR5 ' ~ cr.rows ~ ' row') }}
{% endif %}
    {{ add('CR15.L', 'HALT') }}
{% else %}
    SET LR6 {{ cr.minus_one }} ;;
channel:
    SET LR2 CR1 ;;
packed:
{% if full >= 128 %}
    SET LR3 CR1 ;;
packed_row:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    {{ add('CR15.L', 'INC LR5 1') }}
    INC LR3 1 ; BLT.S LR3 {{ cr.full_rows }} packed_row ;;
{% endif %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    {{ add(cr.tail ~ '.L', 'INC LR5 1') }}
    INC LR2 1 ; BLT.S LR2 {{ cr.groups }} packed ;;
    INC LR4 1 ; BLT.S LR4 {{ cr.channels }} channel ;;
    HALT ;;
{% endif %}
