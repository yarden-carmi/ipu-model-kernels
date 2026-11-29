{% macro add_row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
    INC LR2 128 ;;
{% if out0_d2 % (128 // out0_d3) == 0 %}
{% if out0_d0 * out0_d1 * (out0_d2 // (128 // out0_d3)) > 1 %}
    DEC LR6 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR5 1 ; INC LR1 1 ; BLT.S LR1 {{ cr.loop_limit }} loop ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
{% else %}
    {{ add_row(cr.full_mask ~ '.L') }}
{% endif %}
{% else %}
loop:
    INC LR3 1 ;;
    BEQ LR3 {{ cr.per_plane }} tail ;;
    {{ add_row(cr.full_mask ~ '.L') }}
    INC LR1 1 ; B loop ;;
tail:
    {{ add_row(cr.tail_mask ~ '.L') }}
    SET LR3 CR0 ; INC LR1 1 ; BLT.S LR1 {{ cr.last_row }} loop ;;
{% endif %}
    HALT ;;
