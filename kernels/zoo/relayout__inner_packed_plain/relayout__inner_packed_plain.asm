    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 CR0 ;;
    {% macro copy(mask) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ;;
    {% endmacro %}
plane:
    SET LR4 CR0 ;;
    {% if in0_d2 > 2 %}
group:
    {% if in0_d3 > 64 %}{{ copy(cr.active) }}{% endif %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.mask_regular }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.copy_last }} group ;;
    {% endif %}
    {% if in0_d2 % 2 == 0 %}
    {% if in0_d3 > 64 %}{{ copy(cr.active) }}{% endif %}
    {{ copy(cr.mask_regular) }}
    {% else %}
    {{ copy(cr.mask_final) }}
    {% if in0_d3 > 64 %}{{ copy(cr.zero) }}{% endif %}
    {% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.planes_last }} plane ;;
    HALT ;;
