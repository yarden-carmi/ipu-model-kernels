{% macro copy(mask) %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
{% if in0_d1 % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;; DEC LR1 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    {% if in0_d0 * in0_d2 * in0_d3 * (in0_d1 // 128) > 1 %}
copy_rows:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; BLT.S LR4 {{ cr.last_row }} copy_rows ;;
    {% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;; SET LR2 CR0 ; DEC LR1 1 ; DEC LR4 1 ;;
pixel:
    {% if in0_d1 // 128 %}
    SET LR3 CR0 ;;
full:
    {{ copy(cr.active) }}
    INC LR3 1 ;; BLT.S LR3 {{ cr.full_chunks }} full ;;
    {% endif %}
    {% if in0_d1 % 128 %}{{ copy(cr.tail_channels) }}{% endif %}
    INC LR2 1 ;; BLT.S LR2 {{ cr.pixels }} pixel ;;
    HALT ;;
{% endif %}
