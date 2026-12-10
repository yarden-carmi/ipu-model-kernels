    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    INC LR5 64 ;;
    {% macro copy(first_mask, second_mask, second) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE identity {{ first_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    {% if second %}
    MULT.RC.VE LR5 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ second_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    {% endif %}
    {% endmacro %}
width:
    {% if in0_d1 // 128 %}
    {% if in0_d1 // 128 <= 32 %}
    {% for i in range(in0_d1 // 128) %}
    {{ copy(cr.half, cr.half, true) }}
    {% endfor %}
    {% else %}
    SET LR4 CR0 ;;
chunk:
    {{ copy(cr.half, cr.half, true) }}
    INC LR4 1 ;; BLT.S LR4 {{ cr.full_chunks }} chunk ;;
    {% endif %}
    {% endif %}
    {% if in0_d1 % 128 %}
    {{ copy(cr.last_half if in0_d1 % 128 <= 64 else cr.half, cr.last_half, in0_d1 % 128 > 64) }}
    {% endif %}
    INC LR3 1 ;; BLT.S LR3 {{ cr.widths }} width ;;
    HALT ;;
