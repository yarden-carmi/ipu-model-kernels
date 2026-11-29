{% macro first(mask) %}
    # Advance the store index before the store packet, not alongside it.
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR6 1 ;;
{% endmacro %}
{% macro store(mask, next_row) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; {{ next_row }} ;;
{% endmacro %}
{% set mask = 'CR15.L' if (out0_d3 * out0_d3) % 128 == 0 else cr.tail ~ '.L' %}
    SET LR1 CR0 ; SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d1 * out0_d0 * ((out0_d2 + out0_d3 - 1) // out0_d3) * ((out0_d3 * out0_d3 + 127) // 128) > 1 %}
loop:
    {{ first(mask) }}
    {{ store(mask, 'INC LR1 1 ; LD.MULT R0 LR1 ' ~ cr.in0 ~ ' ; BLT.S LR1 ' ~ cr.limit ~ ' loop') }}
{% endif %}
    # Drain the last row without prefetching beyond the tensor.
    {{ first(mask) }}
    {{ store(mask, 'HALT') }}
