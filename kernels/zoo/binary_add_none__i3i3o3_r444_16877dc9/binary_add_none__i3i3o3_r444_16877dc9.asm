{% macro first(mask) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR6 1 ;;
{% endmacro %}
{% macro store(mask, next) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; {{ next }} ;;
{% endmacro %}
{% set p = 128 // out0_d3 %}
    SET LR1 CR0 ; SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d2 % p == 0 %}
{% if out0_d0 * out0_d1 * ((out0_d2 + p - 1) // p) > 1 %}
loop:
    {{ first(cr.fullmask ~ '.L') }}
    {{ store(cr.fullmask ~ '.L', 'INC LR1 1 ; LD.MULT R0 LR1 ' ~ cr.in0 ~ ' ; BLT.S LR1 ' ~ cr.fast_limit ~ ' loop') }}
{% endif %}
    {{ first(cr.fullmask ~ '.L') }}
    {{ store(cr.fullmask ~ '.L', 'HALT') }}
{% else %}
    SET LR2 CR0 ;;
loop_partial:
    INC LR2 1 ;;
    BEQ LR2 {{ cr.plane_rows }} last_in_plane ;;
    {{ first(cr.fullmask ~ '.L') }}
    {{ store(cr.fullmask ~ '.L', 'INC LR1 1 ; LD.MULT R0 LR1 ' ~ cr.in0 ~ ' ; B loop_partial') }}
last_in_plane:
    {{ first(cr.tail ~ '.L') }}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; BEQ LR1 {{ cr.limit }} finish ;;
    INC LR1 1 ; SET LR2 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ; B loop_partial ;;
finish:
    HALT ;;
{% endif %}
