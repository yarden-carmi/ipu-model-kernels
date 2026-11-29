{% macro row(mask) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
{% endmacro %}
{% if out0_d2 % (128 // out0_d3) == 0 or out0_d2 <= (128 // out0_d3) %}
    DEC LR6 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * ((out0_d2 + (128 // out0_d3) - 1) // (128 // out0_d3)) > 1 %}
loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR5 {{ cr.fast_limit }} loop ;;
{% endif %}
    {{ row(cr.valid ~ '.L') }}
    HALT ;;
{% else %}
    DEC LR6 1 ;;
irregular_loop:
    LD.MULT R0 LR5 {{ cr.in0 }} ; BEQ LR7 {{ cr.plane_last }} last_in_plane ;;
    {{ row(cr.valid ~ '.L') }}
    INC LR7 1 ; B advance ;;
last_in_plane:
    {{ row(cr.tail ~ '.L') }}
    SET LR7 CR0 ;;
advance:
    INC LR5 1 ; BLT.S LR5 {{ cr.limit }} irregular_loop ;;
    HALT ;;
{% endif %}
