{# The layouts match: copy each row in physical order. #}
{% if in0_d2 % 128 == 0 or in0_d2 < 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if in0_d0 * in0_d1 * ((in0_d2 + 127) // 128) > 1 %}
copy:
    INC LR1 1 ; INC LR2 1 ; MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR2 {{ cr.copy_end }} copy ;;
{% endif %}
    INC LR2 1 ; MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 CR0 ;;
plane:
{% if in0_d2 // 128 %}
    SET LR4 CR0 ;;
full:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    INC LR1 1 ; INC LR2 1 ; INC LR4 1 ; MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BLT.S LR4 {{ cr.full_count_r }} full ;;
{% endif %}
{% if in0_d2 % 128 %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    INC LR1 1 ; INC LR2 1 ; MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.plane_count }} plane ;;
    HALT ;;
{% endif %}
